import Foundation

public enum MusicStatsPeriod: Int, CaseIterable {
    case today = 0
    case month = 1
    case year = 2
    case allTime = 3
}

public struct MusicTopTrack: Identifiable, Equatable {
    public var id: String { return self.key }
    public let key: String
    public let title: String
    public let artist: String
    public let listenedMs: Int64
    public let plays: Int
}

public struct MusicTopArtist: Identifiable, Equatable {
    public var id: String { return self.name }
    public let name: String
    public let listenedMs: Int64
    public let tracks: Int
}

public struct MusicRecentTrack: Identifiable, Equatable {
    public var id: String { return self.key }
    public let key: String
    public let title: String
    public let artist: String
    /// Seconds since 1970.
    public let lastPlayed: Double
}

/// A forgotten favorite: the track and how long it was listened to in all.
public struct MusicForgottenTrack: Identifiable, Equatable {
    public var id: String { return self.track.key }
    public let track: MusicRecentTrack
    public let listenedMs: Int64
}

public struct MusicStatsSnapshot: Equatable {
    public var listenedMs: [Int64] = [0, 0, 0, 0]
    public var trackCount: [Int] = [0, 0, 0, 0]
    public var plays: [Int] = [0, 0, 0, 0]
    public var top: [MusicTopTrack] = []
    public var topArtists: [MusicTopArtist] = []
    /// Listening time of the last 7 days, oldest first; the last one is today.
    public var lastWeekMs: [Int64] = Array(repeating: 0, count: 7)
    /// Weekday (1 = Sunday ... 7 = Saturday) of each entry in lastWeekMs.
    public var lastWeekDays: [Int] = Array(repeating: 0, count: 7)
    public var streakDays: Int = 0
    /// Time in the app (on screen), per period like listenedMs.
    public var appMs: [Int64] = [0, 0, 0, 0]
    public var appLastWeekMs: [Int64] = Array(repeating: 0, count: 7)
    /// Listening time of the last 35 days (5 weeks), oldest first; the last one is today.
    public var last35Ms: [Int64] = Array(repeating: 0, count: 35)
    /// Weekday (1 = Sunday ... 7 = Saturday) of the first entry in last35Ms.
    public var last35FirstDay: Int = 1
    /// Listening time of the last 182 days (26 weeks), oldest first; the last one is today.
    public var last182Ms: [Int64] = Array(repeating: 0, count: 182)
    /// Weekday (1 = Sunday ... 7 = Saturday) of the first entry in last182Ms.
    public var last182FirstDay: Int = 1
    public var longestStreak: Int = 0
    public var activeDays: Int = 0
    /// Days with listening in this calendar year.
    public var activeDaysThisYear: Int = 0
    public var bestDayMs: Int64 = 0
    public var artistCount: Int = 0
    /// Listening time of every day with listening.
    public var dayTotals: [Int64] = []
    /// Listening time per hour of the day (0...23), counted since kx7 1.3.
    public var hourMs: [Int64] = Array(repeating: 0, count: 24)

    /// Listening time from 0:00 to 5:59.
    public var nightMs: Int64 {
        return self.hourMs.prefix(6).reduce(0, +)
    }

    /// Listening time of the previous calendar month, to compare with this one.
    public var lastMonthMs: Int64 = 0
    /// Listening time per weekday, all time (index 1 = Sunday ... 7 = Saturday).
    public var weekdayMs: [Int64] = Array(repeating: 0, count: 8)

    /// The weekday with the most listening, or 0 when nothing yet.
    public var topWeekday: Int {
        var best = 0
        for i in 1 ... 7 where self.weekdayMs[i] > 0 && (best == 0 || self.weekdayMs[i] > self.weekdayMs[best]) {
            best = i
        }
        return best
    }

    /// The last tracks this account played, newest first.
    public var recent: [MusicRecentTrack] = []
    /// "Forgotten favorites": tracks listened to a lot that have not played for 30 days (lastPlayed, listened ms).
    public var forgotten: [MusicForgottenTrack] = []
    /// Tracks first heard in the last 7 days, most listened first.
    public var discoveries: [MusicForgottenTrack] = []
    /// The track turned on most often of all time, with its play count.
    public var mostPlayedTitle: String = ""
    public var mostPlayedCount: Int = 0
    /// Listening time of each month of this year, [1] January ... [12] December.
    public var monthMs: [Int64] = Array(repeating: 0, count: 13)

    public func daysOver(_ ms: Int64) -> Int {
        return self.dayTotals.filter { $0 >= ms }.count
    }
}

/// Listening time per day and per track, and time spent in the app per day, for every account.
/// Kept in Application Support/MusicPro/music_stats.json. All access goes through one serial queue.
/// The backup format (export / importBackup) is the same as kx7 for Android, so the copy kept in the
/// account (Saved Messages, #kx7sync) works on both.
public final class MusicStatsStore: @unchecked Sendable {
    public static let shared = MusicStatsStore()

    private struct TrackInfo: Codable {
        var title: String
        var artist: String
        var durationMs: Int64
        var lastPlayed: Double
    }

    private struct DayEntry: Codable {
        var ms: Int64
        var plays: Int
    }

    private struct Data_: Codable {
        var version = 3
        var tracks: [String: TrackInfo] = [:]
        /// Version 1 kept one set per phone; it moves to the first account that plays something.
        var days: [Int: [String: DayEntry]]? = nil
        /// account id -> day key (yyyymmdd) -> track key -> entry
        var owners: [Int64: [Int: [String: DayEntry]]]? = nil
        /// account id -> day key -> milliseconds in the app
        var appTime: [Int64: [Int: Int64]]? = nil
        /// account id -> hour of the day (0...23) -> milliseconds listened, since kx7 1.3
        var hours: [Int64: [Int: Int64]]? = nil
    }

    private let queue = DispatchQueue(label: "MusicStatsStore")
    private var data: Data_?
    private var saveScheduled = false

    /// Bumped whenever stored statistics change, so the cloud copy knows when to update.
    public private(set) var changeStamp: Int64 = 0

    private var fileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("MusicPro", isDirectory: true).appendingPathComponent("music_stats.json")
    }

    private func loaded() -> Data_ {
        if let data = self.data {
            return data
        }
        var result = Data_()
        if let url = self.fileURL, let raw = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(Data_.self, from: raw) {
            result = decoded
        }
        self.data = result
        return result
    }

    private func scheduleSave() {
        self.changeStamp += 1
        if self.saveScheduled {
            return
        }
        self.saveScheduled = true
        self.queue.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.saveNow()
        }
    }

    private func saveNow() {
        self.saveScheduled = false
        guard let data = self.data, let url = self.fileURL else {
            return
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let raw = try JSONEncoder().encode(data)
            try raw.write(to: url, options: .atomic)
        } catch {
        }
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    static func range(_ period: MusicStatsPeriod, today: Int) -> ClosedRange<Int> {
        switch period {
        case .today:
            return today ... today
        case .month:
            return (today / 100 * 100) ... (today / 100 * 100 + 99)
        case .year:
            return (today / 10000 * 10000) ... (today / 10000 * 10000 + 9999)
        case .allTime:
            return 0 ... Int.max
        }
    }

    func record(track: MusicTrack, ms: Int64, plays: Int) {
        let day = MusicStatsStore.dayKey(Date())
        let hour = Calendar.current.component(.hour, from: Date())
        let now = Date().timeIntervalSince1970
        self.queue.async {
            var data = self.loaded()
            data.tracks[track.key] = TrackInfo(title: track.title, artist: track.artist, durationMs: track.durationMs, lastPlayed: now)
            var owners = data.owners ?? [:]
            var days = owners[track.owner] ?? [:]
            if let legacy = data.days, !legacy.isEmpty {
                for (legacyDay, entries) in legacy {
                    days[legacyDay] = entries
                }
                data.days = nil
            }
            var dayEntries = days[day] ?? [:]
            var entry = dayEntries[track.key] ?? DayEntry(ms: 0, plays: 0)
            entry.ms += ms
            entry.plays += plays
            dayEntries[track.key] = entry
            days[day] = dayEntries
            owners[track.owner] = days
            data.owners = owners
            var hours = data.hours ?? [:]
            var ownerHours = hours[track.owner] ?? [:]
            ownerHours[hour] = (ownerHours[hour] ?? 0) + ms
            hours[track.owner] = ownerHours
            data.hours = hours
            let todayMs = dayEntries.values.reduce(Int64(0)) { $0 + $1.ms }
            let recap = MusicStatsStore.weeklyRecapIfDue(data: data, owner: track.owner)
            let monthRecap = MusicStatsStore.monthlyRecapIfDue(data: data, owner: track.owner)
            var bestBefore: Int64 = -1
            if KxGoals.shouldCheckRecord(day: day, todayMs: todayMs) {
                bestBefore = 0
                for (otherDay, entries) in days where otherDay != day {
                    bestBefore = max(bestBefore, entries.values.reduce(Int64(0)) { $0 + $1.ms })
                }
            }
            let recordBefore = bestBefore
            DispatchQueue.main.async {
                if recordBefore >= 0 {
                    KxGoals.checkRecord(day: day, todayMs: todayMs, bestBeforeMs: recordBefore)
                }
                if let monthRecap {
                    KxGoals.notifyMonthly(month: monthRecap.0, totalMs: monthRecap.1, artist: monthRecap.2)
                }
                KxGoals.checkGoal(day: day, todayMs: todayMs)
                if let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) {
                    KxGoals.scheduleStreakReminder(day: day, yesterday: MusicStatsStore.dayKey(yesterday))
                }
                if let recap {
                    KxGoals.notifyWeekly(totalMs: recap.0, artist: recap.1)
                }
            }
            self.data = data
            self.scheduleSave()
        }
    }

    /// On the first listening of a new week: last week's time and top artist, once a week (nil when nothing is due).
    /// On the first listening of a new month: last month's name, time and top artist, once a month (nil when nothing is due).
    private static func monthlyRecapIfDue(data: Data_, owner: Int64) -> (String, Int64, String?)? {
        if !KxGoals.weeklyRecap {
            return nil
        }
        let calendar = Calendar.current
        let now = Date()
        let c = calendar.dateComponents([.year, .month], from: now)
        let month = (c.year ?? 0) * 100 + (c.month ?? 0)
        let last = UserDefaults.standard.integer(forKey: "kx7.recapMonth")
        if last == month {
            return nil
        }
        UserDefaults.standard.set(month, forKey: "kx7.recapMonth")
        if last == 0 {
            return nil // the first month kx7 sees: nothing to sum up yet
        }
        guard let first = calendar.date(from: c), let to = calendar.date(byAdding: .day, value: -1, to: first) else {
            return nil
        }
        let previous = calendar.dateComponents([.year, .month], from: to)
        guard let from = calendar.date(from: previous) else {
            return nil
        }
        let range = MusicStatsStore.dayKey(from) ... MusicStatsStore.dayKey(to)
        var total: Int64 = 0
        var perArtist: [String: (String, Int64)] = [:]
        for (day, entries) in data.owners?[owner] ?? [:] where range.contains(day) {
            for (key, entry) in entries {
                total += entry.ms
                if let artist = data.tracks[key]?.artist, !artist.isEmpty {
                    let current = perArtist[artist.lowercased()] ?? (artist, 0)
                    perArtist[artist.lowercased()] = (current.0, current.1 + entry.ms)
                }
            }
        }
        if total < 60_000 {
            return nil
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: KxLanguage.isRussian ? "ru_RU" : "en_US")
        formatter.dateFormat = "LLLL"
        let top = perArtist.values.max(by: { $0.1 < $1.1 })?.0
        return (formatter.string(from: from), total, top)
    }

    private static func weeklyRecapIfDue(data: Data_, owner: Int64) -> (Int64, String?)? {
        if !KxGoals.weeklyRecap {
            return nil
        }
        let calendar = Calendar.current
        let now = Date()
        let weekday = calendar.component(.weekday, from: now) // 1 Sunday ... 7 Saturday
        guard let monday = calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: now),
              let from = calendar.date(byAdding: .day, value: -7, to: monday),
              let to = calendar.date(byAdding: .day, value: -1, to: monday) else {
            return nil
        }
        let week = MusicStatsStore.dayKey(monday)
        let last = UserDefaults.standard.integer(forKey: "kx7.recapWeek")
        if last == week {
            return nil
        }
        UserDefaults.standard.set(week, forKey: "kx7.recapWeek")
        if last == 0 {
            return nil // the first week kx7 sees: nothing to sum up yet
        }
        let range = MusicStatsStore.dayKey(from) ... MusicStatsStore.dayKey(to)
        var total: Int64 = 0
        var perArtist: [String: (String, Int64)] = [:]
        for (day, entries) in data.owners?[owner] ?? [:] where range.contains(day) {
            for (key, entry) in entries {
                total += entry.ms
                if let artist = data.tracks[key]?.artist, !artist.isEmpty {
                    let current = perArtist[artist.lowercased()] ?? (artist, 0)
                    perArtist[artist.lowercased()] = (current.0, current.1 + entry.ms)
                }
            }
        }
        if total < 60_000 {
            return nil
        }
        let top = perArtist.values.max(by: { $0.1 < $1.1 })?.0
        return (total, top)
    }

    /// Time on screen, reported by KxAppTime about every 10 seconds.
    public func recordAppTime(owner: Int64, ms: Int64) {
        if owner == 0 || ms <= 0 {
            return
        }
        let day = MusicStatsStore.dayKey(Date())
        self.queue.async {
            var data = self.loaded()
            var appTime = data.appTime ?? [:]
            var days = appTime[owner] ?? [:]
            days[day] = (days[day] ?? 0) + ms
            appTime[owner] = days
            data.appTime = appTime
            self.data = data
            self.scheduleSave()
            let todayMs = days[day] ?? 0
            DispatchQueue.main.async {
                KxGoals.checkAppLimit(day: day, todayMs: todayMs)
            }
        }
    }

    public func flushToDisk() {
        self.queue.async {
            self.saveNow()
        }
    }

    public func snapshot(owner: Int64, topPeriod: MusicStatsPeriod, completion: @escaping (MusicStatsSnapshot) -> Void) {
        self.queue.async {
            let data = self.loaded()
            let calendar = Calendar.current
            let today = MusicStatsStore.dayKey(Date())
            let ownerDays = data.owners?[owner] ?? data.days ?? [:]
            var snapshot = MusicStatsSnapshot()
            for period in MusicStatsPeriod.allCases {
                let range = MusicStatsStore.range(period, today: today)
                var total: Int64 = 0
                var plays = 0
                var keys = Set<String>()
                var perTrack: [String: (Int64, Int)] = [:]
                for (day, entries) in ownerDays where range.contains(day) {
                    for (key, entry) in entries {
                        total += entry.ms
                        plays += entry.plays
                        keys.insert(key)
                        if period == topPeriod {
                            let current = perTrack[key] ?? (0, 0)
                            perTrack[key] = (current.0 + entry.ms, current.1 + entry.plays)
                        }
                    }
                }
                snapshot.listenedMs[period.rawValue] = total
                snapshot.trackCount[period.rawValue] = keys.count
                snapshot.plays[period.rawValue] = plays
                if period == topPeriod {
                    snapshot.top = perTrack.sorted(by: { $0.value.0 > $1.value.0 }).prefix(10).map { key, value in
                        let info = data.tracks[key]
                        return MusicTopTrack(key: key, title: info?.title ?? "", artist: info?.artist ?? "", listenedMs: value.0, plays: value.1)
                    }
                    var perArtist: [String: (name: String, ms: Int64, tracks: Int)] = [:]
                    for (key, value) in perTrack {
                        guard let artist = data.tracks[key]?.artist, !artist.isEmpty else {
                            continue
                        }
                        let id = artist.lowercased()
                        let current = perArtist[id] ?? (artist, 0, 0)
                        perArtist[id] = (current.name, current.ms + value.0, current.tracks + 1)
                    }
                    snapshot.topArtists = perArtist.values.sorted(by: { $0.ms > $1.ms }).prefix(5).map {
                        MusicTopArtist(name: $0.name, listenedMs: $0.ms, tracks: $0.tracks)
                    }
                }
                var appTotal: Int64 = 0
                for (day, ms) in data.appTime?[owner] ?? [:] where range.contains(day) {
                    appTotal += ms
                }
                snapshot.appMs[period.rawValue] = appTotal
            }

            func listened(_ day: Int) -> Int64 {
                return (ownerDays[day] ?? [:]).values.reduce(0) { $0 + $1.ms }
            }
            let now = Date()
            for i in 0 ..< 7 {
                if let date = calendar.date(byAdding: .day, value: i - 6, to: now) {
                    let key = MusicStatsStore.dayKey(date)
                    snapshot.lastWeekMs[i] = listened(key)
                    snapshot.lastWeekDays[i] = calendar.component(.weekday, from: date)
                    snapshot.appLastWeekMs[i] = data.appTime?[owner]?[key] ?? 0
                }
            }
            var walk = now
            if listened(MusicStatsStore.dayKey(walk)) <= 0, let yesterday = calendar.date(byAdding: .day, value: -1, to: walk) {
                walk = yesterday
            }
            var streak = 0
            while streak < 3660 && listened(MusicStatsStore.dayKey(walk)) > 0 {
                streak += 1
                guard let previous = calendar.date(byAdding: .day, value: -1, to: walk) else {
                    break
                }
                walk = previous
            }
            snapshot.streakDays = streak

            for i in 0 ..< 182 {
                if let date = calendar.date(byAdding: .day, value: i - 181, to: now) {
                    snapshot.last182Ms[i] = listened(MusicStatsStore.dayKey(date))
                    if i == 0 {
                        snapshot.last182FirstDay = calendar.component(.weekday, from: date)
                    }
                }
            }
            for i in 0 ..< 35 {
                if let date = calendar.date(byAdding: .day, value: i - 34, to: now) {
                    snapshot.last35Ms[i] = listened(MusicStatsStore.dayKey(date))
                    if i == 0 {
                        snapshot.last35FirstDay = calendar.component(.weekday, from: date)
                    }
                }
            }
            let thisMonth = today / 100 * 100
            let previousMonth = thisMonth % 10000 == 100 ? thisMonth - 10000 + 1100 : thisMonth - 100
            var lastMonth: Int64 = 0
            for (day, entries) in ownerDays where day >= previousMonth && day <= previousMonth + 99 {
                lastMonth += entries.values.reduce(0) { $0 + $1.ms }
            }
            snapshot.lastMonthMs = lastMonth
            for (hour, ms) in data.hours?[owner] ?? [:] where hour >= 0 && hour < 24 {
                snapshot.hourMs[hour] = ms
            }
            var previousDay: Int = Int.min
            var run = 0
            var totals: [Int64] = []
            for day in ownerDays.keys.sorted() {
                let total = listened(day)
                if total <= 0 {
                    continue
                }
                totals.append(total)
                if day / 10000 == today / 10000 {
                    snapshot.activeDaysThisYear += 1
                    let month = day / 100 % 100
                    if month >= 1 && month <= 12 {
                        snapshot.monthMs[month] += total
                    }
                }
                snapshot.bestDayMs = max(snapshot.bestDayMs, total)
                var components = DateComponents()
                components.year = day / 10000
                components.month = day / 100 % 100
                components.day = day % 100
                components.hour = 12
                let date = calendar.date(from: components)
                let epochDay = Int((date?.timeIntervalSince1970 ?? 0) / 86400.0)
                if let date {
                    snapshot.weekdayMs[calendar.component(.weekday, from: date)] += total
                }
                run = epochDay == previousDay + 1 ? run + 1 : 1
                previousDay = epochDay
                snapshot.longestStreak = max(snapshot.longestStreak, run)
            }
            snapshot.dayTotals = totals
            snapshot.activeDays = totals.count
            var artists = Set<String>()
            var ownerKeys = Set<String>()
            for (_, entries) in ownerDays {
                for key in entries.keys {
                    ownerKeys.insert(key)
                    if let artist = data.tracks[key]?.artist, !artist.isEmpty {
                        artists.insert(artist.lowercased())
                    }
                }
            }
            snapshot.artistCount = artists.count
            var recent: [MusicRecentTrack] = []
            for key in ownerKeys {
                if let info = data.tracks[key] {
                    recent.append(MusicRecentTrack(key: key, title: info.title, artist: info.artist, lastPlayed: info.lastPlayed))
                }
            }
            recent.sort(by: { $0.lastPlayed > $1.lastPlayed })
            snapshot.recent = Array(recent.prefix(10))
            var perKeyMs: [String: Int64] = [:]
            var perKeyPlays: [String: Int] = [:]
            for (_, entries) in ownerDays {
                for (key, entry) in entries {
                    perKeyMs[key, default: 0] += entry.ms
                    perKeyPlays[key, default: 0] += entry.plays
                }
            }
            if let most = perKeyPlays.max(by: { $0.value < $1.value }), most.value >= 3, let info = data.tracks[most.key] {
                let title = info.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : info.title
                snapshot.mostPlayedTitle = info.artist.isEmpty ? title : info.artist + " — " + title
                snapshot.mostPlayedCount = most.value
            }
            let monthAgo = Date().timeIntervalSince1970 - 30 * 24 * 60 * 60
            var forgotten: [MusicForgottenTrack] = []
            for track in recent where track.lastPlayed > 0 && track.lastPlayed < monthAgo {
                let ms = perKeyMs[track.key] ?? 0
                if ms >= 15 * 60_000 {
                    forgotten.append(MusicForgottenTrack(track: track, listenedMs: ms))
                }
            }
            forgotten.sort(by: { $0.listenedMs > $1.listenedMs })
            snapshot.forgotten = Array(forgotten.prefix(5))
            let weekStartKey = MusicStatsStore.dayKey(Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date())
            var firstDay: [String: Int] = [:]
            for (day, entries) in ownerDays {
                for key in entries.keys {
                    if let known = firstDay[key], known <= day {
                        continue
                    }
                    firstDay[key] = day
                }
            }
            var discoveries: [MusicForgottenTrack] = []
            for track in recent {
                let ms = perKeyMs[track.key] ?? 0
                if let first = firstDay[track.key], first >= weekStartKey, ms >= 60_000 {
                    discoveries.append(MusicForgottenTrack(track: track, listenedMs: ms))
                }
            }
            discoveries.sort(by: { $0.listenedMs > $1.listenedMs })
            snapshot.discoveries = Array(discoveries.prefix(5))

            DispatchQueue.main.async {
                completion(snapshot)
            }
        }
    }

    /// Every day and track as a table (CSV): date, artist, title, minutes, plays.
    public func exportCsv(owner: Int64, completion: @escaping (String) -> Void) {
        self.queue.async {
            let data = self.loaded()
            let ownerDays = data.owners?[owner] ?? data.days ?? [:]
            let quote: (String) -> String = { value in
                var text = value.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
                // a title from a file's tags must not run as a spreadsheet formula
                if let first = text.first, "=+-@\t".contains(first) {
                    text = "'" + text
                }
                return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            var csv = "\u{FEFF}date,artist,title,minutes,plays\n"
            for day in ownerDays.keys.sorted() {
                let date = String(format: "%04d-%02d-%02d", day / 10000, day / 100 % 100, day % 100)
                for (key, entry) in (ownerDays[day] ?? [:]).sorted(by: { $0.value.ms > $1.value.ms }) {
                    let info = data.tracks[key]
                    let fields: [String] = [
                        date,
                        quote(info?.artist ?? ""),
                        quote(info?.title ?? ""),
                        String(format: "%.1f", Double(entry.ms) / 60000.0),
                        String(entry.plays),
                    ]
                    csv += fields.joined(separator: ",")
                    csv += "\n"
                }
            }
            DispatchQueue.main.async {
                completion(csv)
            }
        }
    }

    /// The tracks of one day (0 = today, 1 = yesterday...), most listened first.
    public func dayTracks(owner: Int64, daysAgo: Int, completion: @escaping ([MusicTopTrack]) -> Void) {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        let day = MusicStatsStore.dayKey(date)
        self.queue.async {
            let data = self.loaded()
            let ownerDays = data.owners?[owner] ?? data.days ?? [:]
            let result: [MusicTopTrack] = (ownerDays[day] ?? [:]).sorted(by: { $0.value.ms > $1.value.ms }).prefix(50).map { key, entry in
                let info = data.tracks[key]
                return MusicTopTrack(key: key, title: info?.title ?? "", artist: info?.artist ?? "", listenedMs: entry.ms, plays: entry.plays)
            }
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    /// The tracks of one artist for a period, most listened first.
    public func artistTracks(owner: Int64, artist: String, period: MusicStatsPeriod, completion: @escaping ([MusicTopTrack]) -> Void) {
        self.queue.async {
            let data = self.loaded()
            let range = MusicStatsStore.range(period, today: MusicStatsStore.dayKey(Date()))
            let ownerDays = data.owners?[owner] ?? data.days ?? [:]
            let wanted = artist.lowercased()
            var perTrack: [String: (Int64, Int)] = [:]
            for (day, entries) in ownerDays where range.contains(day) {
                for (key, entry) in entries {
                    guard let info = data.tracks[key], info.artist.lowercased() == wanted else {
                        continue
                    }
                    let current = perTrack[key] ?? (0, 0)
                    perTrack[key] = (current.0 + entry.ms, current.1 + entry.plays)
                }
            }
            let result: [MusicTopTrack] = perTrack.sorted(by: { $0.value.0 > $1.value.0 }).prefix(50).map { key, value in
                let info = data.tracks[key]
                return MusicTopTrack(key: key, title: info?.title ?? "", artist: info?.artist ?? "", listenedMs: value.0, plays: value.1)
            }
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    /// Removes one track from the account's statistics (a song played by accident).
    public func forgetTrack(owner: Int64, key: String, completion: @escaping () -> Void) {
        self.queue.async {
            var data = self.loaded()
            if var ownerDays = data.owners?[owner] {
                for day in Array(ownerDays.keys) {
                    ownerDays[day]?[key] = nil
                }
                data.owners?[owner] = ownerDays
            }
            if var days = data.days {
                for day in Array(days.keys) {
                    days[day]?[key] = nil
                }
                data.days = days
            }
            self.data = data
            self.changeStamp += 1
            self.saveNow()
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    public func reset(owner: Int64, completion: @escaping () -> Void) {
        self.queue.async {
            var data = self.loaded()
            data.owners?[owner] = nil
            data.appTime?[owner] = nil
            data.hours?[owner] = nil
            data.days = nil
            self.data = data
            self.changeStamp += 1
            self.saveNow()
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    /// The account's statistics as JSON, in kx7's shared backup format.
    public func export(owner: Int64, completion: @escaping (Data?) -> Void) {
        self.queue.async {
            let data = self.loaded()
            var rows: [[String: Any]] = []
            for (day, entries) in data.owners?[owner] ?? [:] {
                for (key, entry) in entries {
                    let info = data.tracks[key]
                    rows.append([
                        "day": day,
                        "key": key,
                        "ms": entry.ms,
                        "plays": entry.plays,
                        "title": info?.title ?? "",
                        "artist": info?.artist ?? "",
                        "duration": info?.durationMs ?? 0
                    ])
                }
            }
            var app: [[String: Any]] = []
            for (day, ms) in data.appTime?[owner] ?? [:] {
                app.append(["day": day, "ms": ms])
            }
            let root: [String: Any] = [
                "format": "kx7-music-stats",
                "version": 1,
                "owner": owner,
                "rows": rows,
                "app": app
            ]
            let result = try? JSONSerialization.data(withJSONObject: root, options: [])
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    /// Merges a backup into the account's statistics. A day already present keeps the larger value, so
    /// merging the same copy twice changes nothing. Returns the number of rows, or -1 for a file that is
    /// not a statistics backup.
    public func importBackup(owner: Int64, json: Data, completion: @escaping (Int) -> Void) {
        self.queue.async {
            var count = -1
            if let root = try? JSONSerialization.jsonObject(with: json, options: []) as? [String: Any],
               let format = root["format"] as? String, format == "kx7-music-stats" || format == "telegram-pro-music-stats",
               let rows = root["rows"] as? [[String: Any]] {
                func int64(_ value: Any?) -> Int64 {
                    if let n = value as? NSNumber {
                        return n.int64Value
                    }
                    return 0
                }
                var data = self.loaded()
                var owners = data.owners ?? [:]
                var days = owners[owner] ?? [:]
                for row in rows {
                    guard let key = row["key"] as? String else {
                        continue
                    }
                    let day = Int(int64(row["day"]))
                    if data.tracks[key] == nil {
                        data.tracks[key] = TrackInfo(title: row["title"] as? String ?? "", artist: row["artist"] as? String ?? "", durationMs: int64(row["duration"]), lastPlayed: 0)
                    }
                    var dayEntries = days[day] ?? [:]
                    var entry = dayEntries[key] ?? DayEntry(ms: 0, plays: 0)
                    entry.ms = max(entry.ms, int64(row["ms"]))
                    entry.plays = max(entry.plays, Int(int64(row["plays"])))
                    dayEntries[key] = entry
                    days[day] = dayEntries
                }
                owners[owner] = days
                data.owners = owners
                var appCount = 0
                if let app = root["app"] as? [[String: Any]] {
                    var appTime = data.appTime ?? [:]
                    var appDays = appTime[owner] ?? [:]
                    for row in app {
                        let day = Int(int64(row["day"]))
                        appDays[day] = max(appDays[day] ?? 0, int64(row["ms"]))
                    }
                    appTime[owner] = appDays
                    data.appTime = appTime
                    appCount = app.count
                }
                self.data = data
                self.changeStamp += 1
                self.saveNow()
                count = rows.count + appCount
            }
            DispatchQueue.main.async {
                completion(count)
            }
        }
    }
}

/// What the media players call. Thread-safe; cheap enough to call twice a second.
public final class MusicListeningTracker: @unchecked Sendable {
    public static let shared = MusicListeningTracker()

    private let lock = NSLock()
    private lazy var clock = MusicListeningClock(sink: { track, ms, plays in
        MusicStatsStore.shared.record(track: track, ms: ms, plays: plays)
    })

    /// Music is playing now (Telegram's player or internet music): kx7 gradients move while it does.
    public private(set) var isPlayingNow = false

    private init() {
    }

    private static func nowMs() -> Int64 {
        return Int64(ProcessInfo.processInfo.systemUptime * 1000.0)
    }

    /// - Parameters:
    ///   - track: the music track in the player, nil for voice/video or nothing
    ///   - positionMs: playback position, negative when unknown
    ///   - isPlaying: true only while sound actually plays (not paused or buffering)
    public func update(track: MusicTrack?, positionMs: Int64, isPlaying: Bool) {
        self.isPlayingNow = isPlaying && track != nil
        if Thread.isMainThread {
            MusicSleepTimer.shared.observe(track: track, positionMs: positionMs, isPlaying: isPlaying)
        }
        self.lock.lock()
        defer { self.lock.unlock() }
        self.clock.tick(nowMs: MusicListeningTracker.nowMs(), track: track, positionMs: positionMs, playing: isPlaying)
    }

    public func stop() {
        self.lock.lock()
        self.clock.stop()
        self.lock.unlock()
        MusicStatsStore.shared.flushToDisk()
    }
}
