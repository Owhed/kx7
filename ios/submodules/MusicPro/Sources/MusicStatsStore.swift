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
            self.data = data
            self.scheduleSave()
        }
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

            DispatchQueue.main.async {
                completion(snapshot)
            }
        }
    }

    public func reset(owner: Int64, completion: @escaping () -> Void) {
        self.queue.async {
            var data = self.loaded()
            data.owners?[owner] = nil
            data.appTime?[owner] = nil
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
