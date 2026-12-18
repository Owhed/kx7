import Foundation
import SwiftUI
import UIKit
import UserNotifications

/// Music goals: a daily listening goal and achievements counted from the local statistics. Same set as kx7 for Android.
public enum KxGoals {
    public static let goalChoices: [Int] = [0, 15, 30, 60, 90, 120, 180]

    public static var goalMinutes: Int {
        get { return UserDefaults.standard.object(forKey: "kx7.goalMinutes") as? Int ?? 30 }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.goalMinutes") }
    }

    /// "Tell me when the goal is reached": a notification once a day. On until turned off.
    public static var goalNotify: Bool {
        get { return UserDefaults.standard.object(forKey: "kx7.goalNotify") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.goalNotify") }
    }

    /// "Week in music": a notification on Monday with last week's time and top artist. On until turned off.
    public static var weeklyRecap: Bool {
        get { return UserDefaults.standard.object(forKey: "kx7.weeklyRecap") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.weeklyRecap") }
    }

    /// "New records": a notification the first time a day beats your best day (from 30 minutes on).
    public static var recordNotify: Bool {
        get { return UserDefaults.standard.object(forKey: "kx7.recordNotify") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.recordNotify") }
    }

    /// Cheap check before the best day is looked up: on, 30 minutes or more, not told yet today.
    static func shouldCheckRecord(day: Int, todayMs: Int64) -> Bool {
        return self.recordNotify && todayMs >= 30 * 60_000 && UserDefaults.standard.integer(forKey: "kx7.recordDay") != day
    }

    static func checkRecord(day: Int, todayMs: Int64, bestBeforeMs: Int64) {
        if bestBeforeMs < 30 * 60_000 || todayMs <= bestBeforeMs {
            return
        }
        UserDefaults.standard.set(day, forKey: "kx7.recordDay")
        let content = UNMutableNotificationContent()
        content.title = mpText("🏅 New record!", "🏅 Новый рекорд!")
        content.body = mpText("Today is your most musical day: ", "Сегодня ваш самый музыкальный день: ") + mpDuration(todayMs) + mpText(". The old record was ", ". Прошлый рекорд — ") + mpDuration(bestBeforeMs) + "."
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "kx7.record", content: content, trigger: nil), withCompletionHandler: nil)
    }

    /// "Time limit for kx7": minutes a day after which kx7 reminds you to take a break; 0 is off.
    public static let appLimitChoices: [Int] = [0, 30, 60, 120, 180, 240]

    public static var appLimitMinutes: Int {
        get { return UserDefaults.standard.integer(forKey: "kx7.appLimit") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.appLimit") }
    }

    public static func appLimitName(_ minutes: Int) -> String {
        return minutes <= 0 ? mpText("Off", "Выкл.") : mpDuration(Int64(minutes) * 60_000)
    }

    /// Called with today's time in kx7: reminds once a day when it first passes the limit.
    static func checkAppLimit(day: Int, todayMs: Int64) {
        let limit = self.appLimitMinutes
        if limit <= 0 || todayMs < Int64(limit) * 60_000 {
            return
        }
        if UserDefaults.standard.integer(forKey: "kx7.appLimitDay") == day {
            return
        }
        UserDefaults.standard.set(day, forKey: "kx7.appLimitDay")
        let content = UNMutableNotificationContent()
        content.title = mpText("⏳ Time for a break?", "⏳ Пора отдохнуть?")
        content.body = mpText("You have spent ", "Сегодня вы провели в kx7 ") + mpDuration(todayMs) + mpText(" in kx7 today, more than your limit.", " — больше вашего лимита.")
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "kx7.appLimit", content: content, trigger: nil), withCompletionHandler: nil)
    }

    /// "Streak reminder": at 20:00 a notification when music days in a row would end because nothing was played today.
    public static var streakReminder: Bool {
        get { return UserDefaults.standard.object(forKey: "kx7.streakReminder") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "kx7.streakReminder")
            if !newValue {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kx7.streak"])
            }
        }
    }

    /// Called after listening is recorded: counts the days in a row and, once a day, sets the reminder for tomorrow
    /// 20:00. Listening tomorrow sets it again for the day after, so it only goes off on a day without music.
    static func scheduleStreakReminder(day: Int, yesterday: Int) {
        let defaults = UserDefaults.standard
        let last = defaults.integer(forKey: "kx7.streakDay")
        if last == day {
            return
        }
        let run = last == yesterday ? defaults.integer(forKey: "kx7.streakRun") + 1 : 1
        defaults.set(day, forKey: "kx7.streakDay")
        defaults.set(run, forKey: "kx7.streakRun")
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["kx7.streak"])
        guard self.streakReminder, run >= 2, let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) else {
            return
        }
        var when = Calendar.current.dateComponents([.year, .month, .day], from: tomorrow)
        when.hour = 20
        when.minute = 0
        let content = UNMutableNotificationContent()
        content.title = mpText("🔥 Keep your streak", "🔥 Не прерывайте серию")
        content.body = mpText("You have listened to music ", "Вы слушаете музыку ") + String(run) + mpText(" days in a row. Play something today to keep it going.", " дн. подряд. Включите что-нибудь сегодня, чтобы не прервать серию.")
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        center.add(UNNotificationRequest(identifier: "kx7.streak", content: content, trigger: trigger), withCompletionHandler: nil)
    }

    static func notifyMonthly(month: String, totalMs: Int64, artist: String?) {
        let content = UNMutableNotificationContent()
        content.title = mpText("📅 Your ", "📅 Ваш ") + (KxLanguage.isRussian ? month.lowercased() : month) + mpText(" in music", " в музыке")
        var body = mpText("You listened to music for ", "Вы слушали музыку ") + mpDuration(totalMs)
        if let artist {
            body += mpText(". Artist of the month: ", ". Исполнитель месяца: ") + artist
        }
        content.body = body + "."
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "kx7.month", content: content, trigger: nil), withCompletionHandler: nil)
    }

    static func notifyWeekly(totalMs: Int64, artist: String?) {
        let content = UNMutableNotificationContent()
        content.title = mpText("🎧 Your week in music", "🎧 Ваша неделя в музыке")
        var body = mpText("You listened to music for ", "Вы слушали музыку ") + mpDuration(totalMs)
        if let artist {
            body += mpText(". Top artist: ", ". Топ-исполнитель: ") + artist
        }
        content.body = body + "."
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "kx7.week", content: content, trigger: nil), withCompletionHandler: nil)
    }

    /// Called after listening is recorded with today's total: notifies once when it first reaches the goal.
    static func checkGoal(day: Int, todayMs: Int64) {
        let minutes = self.goalMinutes
        if minutes <= 0 || !self.goalNotify || todayMs < Int64(minutes) * 60_000 {
            return
        }
        if UserDefaults.standard.integer(forKey: "kx7.goalNotifiedDay") == day {
            return
        }
        UserDefaults.standard.set(day, forKey: "kx7.goalNotifiedDay")
        let content = UNMutableNotificationContent()
        content.title = mpText("🎯 Goal reached!", "🎯 Цель взята!")
        content.body = mpText("Today you listened to music for ", "Сегодня вы слушали музыку ") + mpDuration(todayMs) + mpText(". Keep it up!", ". Так держать!")
        let request = UNNotificationRequest(identifier: "kx7.goal", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    public static func goalName(_ minutes: Int) -> String {
        if minutes <= 0 {
            return mpText("Off", "Выключена")
        }
        if minutes % 60 == 0 {
            return "\(minutes / 60)" + mpText(" h a day", " ч в день")
        }
        return "\(minutes)" + mpText(" min a day", " мин в день")
    }

    public struct Achievement: Identifiable, Sendable {
        public let id: String
        public let emoji: String
        public let en: String
        public let ru: String
        public let descEn: String
        public let descRu: String
        public let target: Int64

        public var name: String {
            return mpText(self.en, self.ru)
        }

        public var description: String {
            return mpText(self.descEn, self.descRu)
        }
    }

    public static let achievements: [Achievement] = [
        Achievement(id: "first", emoji: "🎧", en: "First track", ru: "Первый трек", descEn: "Play any track", descRu: "Включите любой трек", target: 1),
        Achievement(id: "hour", emoji: "⏱", en: "First hour", ru: "Первый час", descEn: "Listen for 1 hour", descRu: "Слушайте 1 час", target: 1),
        Achievement(id: "ten", emoji: "🔥", en: "Music lover", ru: "Меломан", descEn: "Listen for 10 hours", descRu: "Слушайте 10 часов", target: 10),
        Achievement(id: "hundred", emoji: "💎", en: "Hundred hours", ru: "Сто часов", descEn: "Listen for 100 hours", descRu: "Слушайте 100 часов", target: 100),
        Achievement(id: "week", emoji: "📅", en: "Week in a row", ru: "Неделя подряд", descEn: "Listen 7 days in a row", descRu: "Слушайте 7 дней подряд", target: 7),
        Achievement(id: "month", emoji: "🏆", en: "Month in a row", ru: "Месяц подряд", descEn: "Listen 30 days in a row", descRu: "Слушайте 30 дней подряд", target: 30),
        Achievement(id: "explorer", emoji: "🧭", en: "Explorer", ru: "Исследователь", descEn: "Hear 50 different tracks", descRu: "Послушайте 50 разных треков", target: 50),
        Achievement(id: "collector", emoji: "📀", en: "Collector", ru: "Коллекционер", descEn: "Hear 500 different tracks", descRu: "Послушайте 500 разных треков", target: 500),
        Achievement(id: "artists", emoji: "🎤", en: "Wide taste", ru: "Широкий вкус", descEn: "Hear 25 different artists", descRu: "Послушайте 25 исполнителей", target: 25),
        Achievement(id: "marathon", emoji: "🏃", en: "Marathon", ru: "Марафон", descEn: "Listen 5 hours in one day", descRu: "Слушайте 5 часов за день", target: 5),
        Achievement(id: "plays", emoji: "🔁", en: "On repeat", ru: "На повторе", descEn: "Reach 1000 plays", descRu: "Наберите 1000 прослушиваний", target: 1000),
        Achievement(id: "goal", emoji: "🎯", en: "Goal keeper", ru: "Цель взята", descEn: "Reach the daily goal 10 days", descRu: "Выполните цель за день 10 раз", target: 10),
        Achievement(id: "owl", emoji: "🦉", en: "Night owl", ru: "Ночная сова", descEn: "Listen 3 hours after midnight", descRu: "Слушайте 3 часа после полуночи", target: 3),
        Achievement(id: "lark", emoji: "🐦", en: "Early bird", ru: "Жаворонок", descEn: "Listen 3 hours from 6 to 9 a.m.", descRu: "Слушайте 3 часа с 6 до 9 утра", target: 3),
        Achievement(id: "globe", emoji: "🌍", en: "Music globe", ru: "Музыкальный глобус", descEn: "Hear 100 different artists", descRu: "Послушайте 100 исполнителей", target: 100),
        Achievement(id: "century", emoji: "🌟", en: "Hundred days", ru: "Сто дней", descEn: "Listen 100 days in a row", descRu: "Слушайте 100 дней подряд", target: 100),
        Achievement(id: "thousand", emoji: "👑", en: "Legend", ru: "Легенда", descEn: "Listen for 1000 hours", descRu: "Слушайте 1000 часов", target: 1000),
        Achievement(id: "weekend", emoji: "🎉", en: "Weekend vibes", ru: "Выходные с музыкой", descEn: "Listen 20 hours on Saturdays and Sundays", descRu: "Слушайте 20 часов по субботам и воскресеньям", target: 20),
        Achievement(id: "pioneer", emoji: "🧭", en: "Pioneer", ru: "Первооткрыватель", descEn: "Find 5 new tracks in a week", descRu: "Найдите 5 новых треков за неделю", target: 5),
        Achievement(id: "quiz", emoji: "🧠", en: "Know-it-all", ru: "Знаток", descEn: "Score 10 in the music quiz", descRu: "Наберите 10 очков в викторине", target: 10),
    ]

    /// What kind of listener the hours say you are; nil with too little data.
    public static func personality(_ s: MusicStatsSnapshot) -> String? {
        let total: Int64 = s.hourMs.reduce(0, +)
        if total < 30 * 60_000 {
            return nil
        }
        var parts: [Int64] = [0, 0, 0, 0] // night 0-5, morning 6-11, day 12-17, evening 18-23
        for hour in 0 ..< 24 {
            parts[hour / 6] += s.hourMs[hour]
        }
        var best = 0
        for i in 1 ..< 4 where parts[i] > parts[best] {
            best = i
        }
        switch best {
        case 0:
            return "🦉 " + mpText("Night owl: you listen most after midnight", "Ночная сова: больше всего слушаете после полуночи")
        case 1:
            return "🐦 " + mpText("Early bird: you listen most in the morning", "Жаворонок: больше всего слушаете утром")
        case 2:
            return "☀️ " + mpText("Daytime listener: music goes with your day", "Дневной слушатель: музыка сопровождает ваш день")
        default:
            return "🌆 " + mpText("Evening listener: you listen most in the evening", "Вечерний слушатель: больше всего слушаете вечером")
        }
    }

    public static func progress(_ a: Achievement, _ s: MusicStatsSnapshot) -> Int64 {
        let all = s.listenedMs[MusicStatsPeriod.allTime.rawValue]
        let hour: Int64 = 3_600_000
        switch a.id {
        case "first":
            return (s.plays[MusicStatsPeriod.allTime.rawValue] > 0 || all > 0) ? 1 : 0
        case "hour", "ten", "hundred", "thousand":
            return all / hour
        case "week", "month", "century":
            return Int64(max(s.longestStreak, s.streakDays))
        case "explorer", "collector":
            return Int64(s.trackCount[MusicStatsPeriod.allTime.rawValue])
        case "artists", "globe":
            return Int64(s.artistCount)
        case "marathon":
            return s.bestDayMs / hour
        case "plays":
            return Int64(s.plays[MusicStatsPeriod.allTime.rawValue])
        case "goal":
            let minutes = self.goalMinutes
            return minutes <= 0 ? 0 : Int64(s.daysOver(Int64(minutes) * 60_000))
        case "owl":
            return s.nightMs / hour
        case "lark":
            return (s.hourMs[6] + s.hourMs[7] + s.hourMs[8]) / hour
        case "weekend":
            let saturday: Int64 = s.weekdayMs.count > 7 ? s.weekdayMs[7] : 0
            let sunday: Int64 = s.weekdayMs.count > 1 ? s.weekdayMs[1] : 0
            return (saturday + sunday) / hour
        case "pioneer":
            return Int64(s.discoveries.count)
        case "quiz":
            return Int64(UserDefaults.standard.integer(forKey: "kx7.quizBest"))
        default:
            return 0
        }
    }

    public static func unlockedCount(_ s: MusicStatsSnapshot) -> Int {
        return self.achievements.filter { self.progress($0, s) >= $0.target }.count
    }
}

private let goalColors: [Color] = [Color(red: 0.63, green: 0.36, blue: 1.0), Color(red: 0.94, green: 0.33, blue: 0.61)]

struct KxGoalCard: View {
    let todayMs: Int64
    let goalMinutes: Int

    private var goalMs: Int64 {
        return Int64(max(1, self.goalMinutes)) * 60_000
    }

    private var progress: Double {
        return min(1.0, Double(self.todayMs) / Double(self.goalMs))
    }

    private var titleText: String {
        if self.progress >= 1.0 {
            return mpText("Goal reached! 🎯", "Цель взята! 🎯")
        }
        let minutes: Int64 = self.todayMs / 60_000
        return String(minutes) + mpText(" of ", " из ") + String(self.goalMinutes) + mpText(" min today", " мин сегодня")
    }

    private var footerText: String {
        if self.progress >= 1.0 {
            return mpText("Every day you reach it counts.", "Каждый такой день засчитывается.")
        }
        let left: Int64 = max(1, (self.goalMs - self.todayMs + 59_999) / 60_000)
        return mpText("Left: ", "Осталось: ") + String(left) + mpText(" min", " мин")
    }

    var body: some View {
        let progress = self.progress
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(self.titleText)
                    .font(.headline)
                Spacer()
                Text("\(Int((progress * 100).rounded()))%").font(.subheadline).foregroundColor(.secondary)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.2))
                    Capsule()
                        .fill(LinearGradient(colors: goalColors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(progress > 0 ? 14 : 0, geometry.size.width * CGFloat(progress)))
                }
            }
            .frame(height: 14)
            Text(self.footerText)
                .font(.footnote).foregroundColor(.secondary)
        }
        .padding(.vertical, 6)
    }
}

private func kxWeekdayShort(_ weekday: Int) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: mpText("en", "ru"))
    let names = formatter.shortWeekdaySymbols ?? []
    return weekday >= 1 && weekday <= names.count ? names[weekday - 1] : ""
}

/// A 7x5 calendar of the last 35 days: the more you listened, the brighter the square.
struct KxMonthGrid: View {
    let values: [Int64]
    let firstWeekday: Int
    let owner: Int64
    @State private var selected: Int?
    @State private var dayTracks: [MusicTopTrack] = []

    private func select(_ i: Int) {
        if self.selected == i {
            self.selected = nil
            return
        }
        self.selected = i
        self.dayTracks = []
        MusicStatsStore.shared.dayTracks(owner: self.owner, daysAgo: 34 - i) { tracks in
            if self.selected == i {
                self.dayTracks = tracks
            }
        }
    }

    private func dayTitle(_ i: Int) -> String {
        let daysAgo = 34 - i
        if daysAgo == 0 {
            return mpText("Today", "Сегодня")
        } else if daysAgo == 1 {
            return mpText("Yesterday", "Вчера")
        }
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: KxLanguage.isRussian ? "ru_RU" : "en_US")
        formatter.setLocalizedDateFormatFromTemplate("d MMMM")
        return formatter.string(from: date)
    }

    private func cell(_ i: Int, maxValue: Int64) -> some View {
        let value = i < self.values.count ? self.values[i] : 0
        let opacity: Double = value <= 0 ? 0.15 : 0.35 + 0.65 * min(1.0, Double(value) / Double(maxValue))
        let color: Color = value <= 0 ? Color.secondary : goalColors[0]
        return RoundedRectangle(cornerRadius: 6)
            .fill(color.opacity(opacity))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(self.selected == i ? Color.accentColor : Color.primary, lineWidth: self.selected == i ? 3 : (i == 34 ? 2 : 0)))
            .aspectRatio(1, contentMode: .fit)
            .contentShape(Rectangle())
            .onTapGesture {
                self.select(i)
            }
    }

    var body: some View {
        let maxValue = max(1, self.values.max() ?? 1)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(0 ..< 7, id: \.self) { col in
                    Text(kxWeekdayShort((self.firstWeekday - 1 + col) % 7 + 1)).font(.system(size: 11)).foregroundColor(.secondary)
                }
                ForEach(0 ..< 35, id: \.self) { i in
                    self.cell(i, maxValue: maxValue)
                }
            }
            if let selected = self.selected {
                VStack(alignment: .leading, spacing: 4) {
                    Text(self.dayTitle(selected) + " · " + mpDuration(selected < self.values.count ? self.values[selected] : 0)).font(.subheadline.bold())
                    if self.dayTracks.isEmpty {
                        Text(mpText("No music this day.", "В этот день музыки не было.")).font(.footnote).foregroundColor(.secondary)
                    }
                    ForEach(self.dayTracks.prefix(8)) { track in
                        HStack {
                            Text((track.artist.isEmpty ? "" : track.artist + " — ") + (track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title))
                                .font(.footnote).lineLimit(1)
                            Spacer()
                            Text(mpDuration(track.listenedMs)).font(.footnote).foregroundColor(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
    }
}

/// Seven bars, Monday to Sunday: all-time listening per day of the week, the best one bright.
struct KxWeekdayBars: View {
    let values: [Int64]

    var body: some View {
        let order: [Int] = [2, 3, 4, 5, 6, 7, 1]
        let maxValue: Int64 = max(1, order.map { $0 < self.values.count ? self.values[$0] : 0 }.max() ?? 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(order, id: \.self) { day in
                let value: Int64 = day < self.values.count ? self.values[day] : 0
                let fraction = CGFloat(value) / CGFloat(maxValue)
                VStack(spacing: 4) {
                    Text(value > 0 ? String(format: "%.1f", Double(value) / 3_600_000.0) : " ")
                        .font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(goalColors[0].opacity(value <= 0 ? 0.2 : (value == maxValue ? 1.0 : 0.6)))
                        .frame(height: max(4.0, 80.0 * fraction))
                    Text(kxWeekdayShort(day)).font(.system(size: 11)).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 120, alignment: .bottom)
        .padding(.vertical, 6)
    }
}

/// 26 weeks as a grid like a contributions calendar: a column per week, Monday on top, today last.
struct KxHalfYearGrid: View {
    let values: [Int64]
    let firstWeekday: Int
    let owner: Int64
    @State private var selected: Int?
    @State private var dayTracks: [MusicTopTrack] = []

    private var shift: Int {
        return (self.firstWeekday + 5) % 7
    }

    private func select(_ i: Int) {
        if self.selected == i {
            self.selected = nil
            return
        }
        self.selected = i
        self.dayTracks = []
        MusicStatsStore.shared.dayTracks(owner: self.owner, daysAgo: 181 - i) { tracks in
            if self.selected == i {
                self.dayTracks = tracks
            }
        }
    }

    private func dayTitle(_ i: Int) -> String {
        let daysAgo = 181 - i
        if daysAgo == 0 {
            return mpText("Today", "Сегодня")
        } else if daysAgo == 1 {
            return mpText("Yesterday", "Вчера")
        }
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: KxLanguage.isRussian ? "ru_RU" : "en_US")
        formatter.setLocalizedDateFormatFromTemplate("d MMMM")
        return formatter.string(from: date)
    }

    @ViewBuilder
    private func cell(column: Int, row: Int, maxValue: Int64) -> some View {
        let i = column * 7 + row - self.shift
        if i >= 0 && i < self.values.count {
            let value = self.values[i]
            let opacity: Double = value <= 0 ? 0.15 : 0.3 + 0.7 * min(1.0, Double(value) / Double(maxValue))
            let color: Color = value <= 0 ? Color.secondary : goalColors[0]
            RoundedRectangle(cornerRadius: 2)
                .fill(color.opacity(opacity))
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.accentColor, lineWidth: self.selected == i ? 2 : 0))
                .aspectRatio(1, contentMode: .fit)
                .contentShape(Rectangle())
                .onTapGesture {
                    self.select(i)
                }
        } else {
            Color.clear.aspectRatio(1, contentMode: .fit)
        }
    }

    var body: some View {
        let maxValue: Int64 = max(1, self.values.max() ?? 1)
        VStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(0 ..< 27, id: \.self) { column in
                    VStack(spacing: 2) {
                        ForEach(0 ..< 7, id: \.self) { row in
                            self.cell(column: column, row: row, maxValue: maxValue)
                        }
                    }
                }
            }
            if let selected = self.selected {
                VStack(alignment: .leading, spacing: 4) {
                    Text(self.dayTitle(selected) + " · " + mpDuration(selected < self.values.count ? self.values[selected] : 0)).font(.subheadline.bold())
                    if self.dayTracks.isEmpty {
                        Text(mpText("No music this day.", "В этот день музыки не было.")).font(.footnote).foregroundColor(.secondary)
                    }
                    ForEach(self.dayTracks.prefix(8)) { track in
                        HStack {
                            Text((track.artist.isEmpty ? "" : track.artist + " — ") + (track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title))
                                .font(.footnote).lineLimit(1)
                            Spacer()
                            Text(mpDuration(track.listenedMs)).font(.footnote).foregroundColor(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
    }
}

private let achievementGradients: [[Color]] = [
    [Color(red: 0.24, green: 0.55, blue: 1.0), Color(red: 0.15, green: 0.76, blue: 0.91)],
    [Color(red: 0.63, green: 0.36, blue: 1.0), Color(red: 0.94, green: 0.33, blue: 0.61)],
    [Color(red: 1.0, green: 0.54, blue: 0.24), Color(red: 0.95, green: 0.29, blue: 0.24)],
    [Color(red: 0.13, green: 0.70, blue: 0.42), Color(red: 0.09, green: 0.64, blue: 0.63)],
]

struct KxAchievementTile: View {
    let achievement: KxGoals.Achievement
    let progress: Int64
    let index: Int

    var body: some View {
        let done = self.progress >= self.achievement.target
        let shown = min(self.progress, self.achievement.target)
        let fraction = CGFloat(shown) / CGFloat(max(1, self.achievement.target))
        HStack(alignment: .top, spacing: 8) {
            Text(self.achievement.emoji).font(.system(size: 24)).opacity(done ? 1.0 : 0.45)
            VStack(alignment: .leading, spacing: 3) {
                Text(self.achievement.name).font(.system(size: 14, weight: .bold)).lineLimit(1)
                    .foregroundColor(done ? .white : .primary)
                Text(self.achievement.description).font(.system(size: 11)).lineLimit(2).minimumScaleFactor(0.85)
                    .foregroundColor(done ? Color.white.opacity(0.85) : .secondary)
                if done {
                    Text("✓").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                } else {
                    HStack(spacing: 6) {
                        Text("\(shown) / \(self.achievement.target)").font(.system(size: 11)).foregroundColor(.secondary)
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.secondary.opacity(0.25))
                                Capsule().fill(achievementGradients[self.index % 4][0]).frame(width: geometry.size.width * fraction)
                            }
                        }
                        .frame(height: 5)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .background(
            Group {
                if done {
                    LinearGradient(colors: achievementGradients[self.index % 4], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    LinearGradient(colors: [Color.secondary.opacity(0.12), Color.secondary.opacity(0.12)], startPoint: .top, endPoint: .bottom)
                }
            }
        )
        .cornerRadius(14)
    }
}

extension KxAchievementTile {
    /// An unlocked achievement as a square picture: the emoji, its name and what it took.
    static func picture(_ a: KxGoals.Achievement) -> UIImage {
        let size = CGSize(width: 1080, height: 1080)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let classic: [UIColor] = [UIColor(red: 0.12, green: 0.11, blue: 0.29, alpha: 1.0), UIColor(red: 0.29, green: 0.25, blue: 0.91, alpha: 1.0), UIColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 1.0)]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: KxWrapped.cardColors(classic), locations: [0.0, 0.55, 1.0]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            cg.setFillColor(UIColor.white.withAlphaComponent(0.13).cgColor)
            cg.fillEllipse(in: CGRect(x: size.width / 2.0 - 250.0, y: 150.0, width: 500.0, height: 500.0))
            cg.fillEllipse(in: CGRect(x: size.width / 2.0 - 190.0, y: 210.0, width: 380.0, height: 380.0))

            func draw(_ text: String, _ y: CGFloat, _ font: UIFont, _ alpha: CGFloat) {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                style.lineBreakMode = .byTruncatingTail
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: style]
                (text as NSString).draw(with: CGRect(x: 60.0, y: y, width: size.width - 120.0, height: ceil(font.lineHeight)), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil)
            }
            draw(a.emoji, 270.0, .systemFont(ofSize: 220.0), 1.0)
            draw(mpText("ACHIEVEMENT UNLOCKED", "ДОСТИЖЕНИЕ ПОЛУЧЕНО"), 715.0, .systemFont(ofSize: 44.0, weight: .medium), 0.8)
            draw(a.name, 780.0, .systemFont(ofSize: 96.0, weight: .bold), 1.0)
            draw(a.description, 905.0, .systemFont(ofSize: 46.0, weight: .regular), 0.87)
            draw("kx7", size.height - 80.0, .systemFont(ofSize: 34.0, weight: .medium), 0.67)
        }
    }
}

struct KxAchievementsGrid: View {
    let snapshot: MusicStatsSnapshot

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(KxGoals.achievements.enumerated()), id: \.element.id) { index, achievement in
                KxAchievementTile(achievement: achievement, progress: KxGoals.progress(achievement, self.snapshot), index: index)
                    .contextMenu {
                        if KxGoals.progress(achievement, self.snapshot) >= achievement.target {
                            Button(action: {
                                KxWrapped.presentShare([KxAchievementTile.picture(achievement)])
                            }) {
                                Label(mpText("Share", "Поделиться"), systemImage: "square.and.arrow.up")
                            }
                        }
                    }
            }
        }
        .padding(.vertical, 6)
    }
}

/// "just now", "5 min ago", "3 h ago", "yesterday" or a date.
func kxAgo(_ time: Double) -> String {
    if time <= 0 {
        return ""
    }
    let diff = Date().timeIntervalSince1970 - time
    if diff < 60 {
        return mpText("just now", "только что")
    } else if diff < 3600 {
        return String(Int(diff / 60)) + mpText(" min ago", " мин назад")
    } else if diff < 86400 {
        return String(Int(diff / 3600)) + mpText(" h ago", " ч назад")
    } else if diff < 2 * 86400 {
        return mpText("yesterday", "вчера")
    }
    let formatter = DateFormatter()
    formatter.dateFormat = "dd.MM"
    return formatter.string(from: Date(timeIntervalSince1970: time))
}

/// The last tracks this account played, newest first.
struct KxRecentSection: View {
    let tracks: [MusicRecentTrack]

    var body: some View {
        if !self.tracks.isEmpty {
            Section(header: Text(mpText("Recently played", "Недавно играло"))) {
                ForEach(self.tracks) { track in
                    HStack(spacing: 12) {
                        Image(systemName: "music.note").foregroundColor(.secondary).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title).lineLimit(1)
                            Text(track.artist.isEmpty ? mpText("Unknown artist", "Неизвестный исполнитель") : track.artist)
                                .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(kxAgo(track.lastPlayed)).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
    }
}

/// Tracks you listened to a lot that have not played for a month.
struct KxForgottenSection: View {
    let tracks: [MusicForgottenTrack]

    var body: some View {
        if !self.tracks.isEmpty {
            Section(header: Text(mpText("Forgotten favorites", "Забытые любимые")), footer: Text(mpText(
                "Tracks you listened to a lot that have not played for a month. Time to bring them back?",
                "Треки, которые вы много слушали, но не включали больше месяца. Пора вернуть?"))) {
                ForEach(self.tracks) { item in
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.counterclockwise").foregroundColor(.secondary).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : item.track.title).lineLimit(1)
                            Text((item.track.artist.isEmpty ? mpText("Unknown artist", "Неизвестный исполнитель") : item.track.artist) + " · " + mpDuration(item.listenedMs))
                                .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(kxAgo(item.track.lastPlayed)).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
    }
}

/// "New this week": tracks first heard in the last 7 days.
struct KxDiscoveriesSection: View {
    let tracks: [MusicForgottenTrack]

    var body: some View {
        if !self.tracks.isEmpty {
            Section(header: Text(mpText("New this week", "Новое за неделю")), footer: Text(mpText(
                "Tracks you heard for the first time in the last 7 days.",
                "Треки, которые вы впервые услышали за последние 7 дней."))) {
                ForEach(self.tracks) { item in
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").foregroundColor(.secondary).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : item.track.title).lineLimit(1)
                            Text(item.track.artist.isEmpty ? mpText("Unknown artist", "Неизвестный исполнитель") : item.track.artist)
                                .font(.footnote).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(mpDuration(item.listenedMs)).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
    }
}

extension KxGoals {
    /// Achievements unlocked since the last call, remembered per account; the first call only remembers.
    static func newlyUnlocked(_ s: MusicStatsSnapshot, owner: Int64) -> [Achievement] {
        let key = "kx7.achievementsSeen.\(owner)"
        let seen = UserDefaults.standard.string(forKey: key)
        let seenSet = Set((seen ?? "").split(separator: ",").map(String.init))
        var now: [String] = []
        var fresh: [Achievement] = []
        for a in self.achievements where self.progress(a, s) >= a.target {
            now.append(a.id)
            if seen != nil && !seenSet.contains(a.id) {
                fresh.append(a)
            }
        }
        let value = now.joined(separator: ",")
        if value != seen {
            UserDefaults.standard.set(value, forKey: key)
        }
        return fresh
    }
}

/// 24 bars, one per hour of the day: when you listen.
struct KxHourBars: View {
    let values: [Int64]

    private func color(_ hour: Int) -> Color {
        if hour < 6 {
            return achievementGradients[1][0]
        } else if hour < 12 {
            return achievementGradients[2][0]
        } else if hour < 18 {
            return achievementGradients[0][0]
        }
        return achievementGradients[3][0]
    }

    private func bar(_ hour: Int, maxValue: Int64) -> some View {
        let value: Int64 = hour < self.values.count ? self.values[hour] : 0
        let height: CGFloat = value <= 0 ? 3 : max(5, 80 * CGFloat(value) / CGFloat(maxValue))
        return VStack(spacing: 3) {
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 2)
                .fill(self.color(hour).opacity(value > 0 ? 1.0 : 0.25))
                .frame(height: height)
            Text(hour % 6 == 0 ? String(hour) : " ").font(.system(size: 10)).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        let maxValue: Int64 = max(1, self.values.max() ?? 1)
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0 ..< 24, id: \.self) { hour in
                self.bar(hour, maxValue: maxValue)
            }
        }
        .frame(height: 110)
        .padding(.vertical, 6)
    }
}

/// The tracks of one artist from the top list, for the selected period.
struct KxArtistView: View {
    let owner: Int64
    let artist: String
    let period: MusicStatsPeriod
    let periodTitle: String
    @State private var tracks: [MusicTopTrack] = []
    @State private var loaded = false

    var body: some View {
        List {
            Section(header: Text(self.periodTitle)) {
                if self.loaded && self.tracks.isEmpty {
                    Text(mpText("No tracks for this period.", "За этот период треков нет.")).foregroundColor(.secondary)
                }
                ForEach(Array(self.tracks.enumerated()), id: \.element.key) { index, track in
                    HStack(spacing: 12) {
                        Text(String(index + 1)).font(.headline).frame(width: 26).foregroundColor(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title).lineLimit(1)
                            Text(String(track.plays) + "×").font(.footnote).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text(mpDuration(track.listenedMs)).font(.subheadline.bold()).foregroundColor(.accentColor)
                    }
                }
            }
        }
        .navigationBarTitle(self.artist, displayMode: .inline)
        .onAppear {
            MusicStatsStore.shared.artistTracks(owner: self.owner, artist: self.artist, period: self.period) { tracks in
                self.tracks = tracks
                self.loaded = true
            }
        }
    }
}

/// A quiz on your own music: two of your top tracks of all time, which one played longer. A wrong answer ends the run.
struct KxQuizView: View {
    let owner: Int64
    @State private var tracks: [MusicTopTrack] = []
    @State private var pair: (MusicTopTrack, MusicTopTrack)?
    /// Every third question: "Who performs this track?" with three artists.
    @State private var artistQuestion: (MusicTopTrack, [String])?
    @State private var score = 0
    @State private var best = UserDefaults.standard.integer(forKey: "kx7.quizBest")
    @State private var result: String?
    @State private var over = false
    @State private var loaded = false

    private func name(_ track: MusicTopTrack) -> String {
        let title = track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title
        return track.artist.isEmpty ? title : track.artist + " — " + title
    }

    private func makeArtistQuestion() -> (MusicTopTrack, [String])? {
        let withArtist = self.tracks.filter { !$0.artist.isEmpty && !$0.title.isEmpty }
        var artists: [String] = []
        for track in withArtist where !artists.contains(where: { $0.lowercased() == track.artist.lowercased() }) {
            artists.append(track.artist)
        }
        guard artists.count >= 3, let track = withArtist.randomElement() else {
            return nil
        }
        var options: [String] = [track.artist]
        for artist in artists.shuffled() where options.count < 3 && !options.contains(where: { $0.lowercased() == artist.lowercased() }) {
            options.append(artist)
        }
        return (track, options.shuffled())
    }

    private func answerArtist(_ picked: String, _ question: (MusicTopTrack, [String])) {
        if picked.lowercased() == question.0.artist.lowercased() {
            self.score += 1
            if self.score > self.best {
                self.best = self.score
                UserDefaults.standard.set(self.best, forKey: "kx7.quizBest")
            }
            self.result = mpText("Right! +1", "Верно! +1") + "\n" + self.name(question.0)
            self.nextPair()
        } else {
            self.result = mpText("Not quite.", "Не угадали.") + "\n" + self.name(question.0)
            self.over = true
        }
    }

    private func nextPair() {
        self.artistQuestion = nil
        guard self.tracks.count >= 3 else {
            self.pair = nil
            return
        }
        if self.score % 3 == 2, let question = self.makeArtistQuestion() {
            self.pair = nil
            self.artistQuestion = question
            return
        }
        for _ in 0 ..< 20 {
            let a = Int.random(in: 0 ..< self.tracks.count)
            var b = Int.random(in: 0 ..< self.tracks.count - 1)
            if b >= a {
                b += 1
            }
            if self.tracks[a].listenedMs != self.tracks[b].listenedMs {
                self.pair = (self.tracks[a], self.tracks[b])
                return
            }
        }
        self.pair = nil
    }

    private func answer(_ picked: MusicTopTrack, _ other: MusicTopTrack) {
        let pickedLine: String = self.name(picked) + ": " + mpDuration(picked.listenedMs)
        let otherLine: String = self.name(other) + ": " + mpDuration(other.listenedMs)
        let detail: String = pickedLine + "\n" + otherLine
        if picked.listenedMs > other.listenedMs {
            self.score += 1
            if self.score > self.best {
                self.best = self.score
                UserDefaults.standard.set(self.best, forKey: "kx7.quizBest")
            }
            self.result = mpText("Right! +1", "Верно! +1") + "\n" + detail
            self.nextPair()
        } else {
            self.result = mpText("Not quite.", "Не угадали.") + "\n" + detail
            self.over = true
        }
    }

    private func answerButton(_ picked: MusicTopTrack, _ other: MusicTopTrack) -> some View {
        Button(action: { self.answer(picked, other) }) {
            Text(self.name(picked)).multilineTextAlignment(.leading)
        }
        .disabled(self.over)
    }

    var body: some View {
        List {
            Section(header: Text(mpText("Score: ", "Счёт: ") + String(self.score) + "   ·   " + mpText("Best: ", "Рекорд: ") + String(self.best))) {
                if self.loaded && self.tracks.count < 3 {
                    Text(mpText("Listen to a few more tracks first: the quiz needs at least 3.", "Сначала послушайте ещё треков: для викторины нужно хотя бы 3.")).foregroundColor(.secondary)
                } else if let question = self.artistQuestion {
                    Text(mpText("Who performs «", "Кто исполняет «") + question.0.title + "»?").font(.headline)
                    ForEach(question.1, id: \.self) { artist in
                        Button(artist) {
                            self.answerArtist(artist, question)
                        }
                        .disabled(self.over)
                    }
                } else if let pair = self.pair {
                    Text(mpText("Which did you play more?", "Что вы слушали больше?")).font(.headline)
                    self.answerButton(pair.0, pair.1)
                    self.answerButton(pair.1, pair.0)
                }
            }
            if let result = self.result {
                Section {
                    Text(result).font(.footnote)
                    if self.over {
                        Button(mpText("Play again", "Ещё раз")) {
                            self.score = 0
                            self.over = false
                            self.result = nil
                            self.nextPair()
                        }
                    }
                }
            }
        }
        .navigationBarTitle(mpText("Music quiz", "Музыкальная викторина"), displayMode: .inline)
        .onAppear {
            if self.loaded {
                return
            }
            MusicStatsStore.shared.snapshot(owner: self.owner, topPeriod: .allTime) { snapshot in
                self.tracks = snapshot.top
                self.loaded = true
                self.nextPair()
            }
        }
    }
}

/// 12 bars, one per month of this year, with the hours over the longest.
struct KxMonthBars: View {
    let values: [Int64]

    private static let lettersEn = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
    private static let lettersRu = ["Я", "Ф", "М", "А", "М", "И", "И", "А", "С", "О", "Н", "Д"]

    private func value(_ month: Int) -> Int64 {
        return month < self.values.count ? self.values[month] : 0
    }

    private func bar(_ month: Int, maxValue: Int64, best: Int, current: Int) -> some View {
        let value = self.value(month)
        let height: CGFloat = value <= 0 ? 3 : max(5, 70 * CGFloat(value) / CGFloat(maxValue))
        let opacity: Double = month > current ? 0.18 : (month == current ? 1.0 : 0.7)
        let letters = KxLanguage.isRussian ? KxMonthBars.lettersRu : KxMonthBars.lettersEn
        let hours = max(1, Int((Double(value) / 3_600_000.0).rounded()))
        return VStack(spacing: 3) {
            Spacer(minLength: 0)
            Text(month == best && value > 0 ? String(hours) + mpText("h", "ч") : " ")
                .font(.system(size: 10)).foregroundColor(.secondary).fixedSize()
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.accentColor.opacity(opacity))
                .frame(height: height)
            Text(letters[month - 1]).font(.system(size: 10)).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        var best = 0
        var maxValue: Int64 = 1
        for month in 1 ... 12 where self.value(month) > maxValue {
            maxValue = self.value(month)
            best = month
        }
        let current = Calendar.current.component(.month, from: Date())
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(1 ... 12, id: \.self) { month in
                self.bar(month, maxValue: maxValue, best: best, current: current)
            }
        }
        .frame(height: 120)
        .padding(.vertical, 6)
    }
}
