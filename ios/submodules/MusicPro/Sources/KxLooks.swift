import Foundation
import SwiftUI
import UIKit

/// Ready-made looks (accent and background at once), "Surprise me" and look codes shared with kx7 for Android.
public extension KxTheme {
    static let lookNames: [(String, String)] = [
        ("Discord", "Discord"), ("Midnight", "Полночь"), ("Crimson", "Багровый"), ("Ocean", "Океан"),
        ("Forest", "Лес"), ("Sunset", "Закат"), ("Sakura", "Сакура"), ("Amethyst", "Аметист"),
        ("Gold", "Золото"), ("Mono", "Моно"), ("Mint", "Мята"), ("Navy", "Тёмно-синий"),
        ("Cyberpunk", "Киберпанк"), ("Coffee", "Кофе"), ("Lavender", "Лаванда"), ("Lime", "Лайм"),
        ("Arctic", "Арктика"), ("Ruby", "Рубин"), ("Peach", "Персик"), ("Deep teal", "Морская глубина"),
        ("Emerald", "Изумруд"), ("Grape", "Виноград"), ("Rose gold", "Розовое золото"), ("Blood moon", "Кровавая луна"), ("Bubblegum", "Жвачка"), ("Electric", "Электрик"),
        ("Honey", "Мёд"), ("Steel", "Сталь"), ("Toxic", "Токсик"), ("Cherry", "Вишня"), ("Turquoise", "Бирюза"), ("Snow", "Снег"),
    ]
    /// 0 means Discord's own accent.
    static let lookAccents: [UInt32] = [
        0, 0xFF6366F1, 0xFFEF4444, 0xFF0EA5E9, 0xFF22C55E, 0xFFF97316,
        0xFFEC4899, 0xFFA855F7, 0xFFEAB308, 0xFF9CA3AF, 0xFF14B8A6, 0xFF1E3A8A,
        0xFFFF2A6D, 0xFF8B5E3C, 0xFFB794F4, 0xFF84CC16,
        0xFF7DD3FC, 0xFFBE123C, 0xFFFB923C, 0xFF0F766E,
        0xFF10B981, 0xFF7E22CE, 0xFFB76E79, 0xFF991B1B, 0xFFF472B6, 0xFF2563EB, 0xFFF59E0B, 0xFF64748B, 0xFF39FF14, 0xFFE11D48, 0xFF06B6D4, 0xFFFFFFFF,
    ]
    static let lookBackgrounds: [Int] = [0, 1, 3, 2, 2, 3, 2, 3, 1, 1, 2, 3, 3, 2, 2, 1, 2, 1, 2, 3, 3, 1, 2, 1, 3, 1, 2, 2, 1, 3, 3, 1]

    static func lookName(_ index: Int) -> String {
        return mpText(self.lookNames[index].0, self.lookNames[index].1)
    }

    static func lookColor(_ index: Int) -> UInt32 {
        let accent = self.lookAccents[index]
        return accent == 0 ? self.discordBlue : accent
    }

    static func applyLook(_ index: Int) {
        let accent = self.lookAccents[index]
        self.accentMode = accent == 0 ? self.accentDiscord : self.accentCustom
        self.customColor = accent == 0 ? self.discordBlue : accent
        self.background = self.lookBackgrounds[index]
    }

    static func surprise() {
        self.accentMode = self.accentCustom
        self.customColor = self.palette[Int.random(in: 0 ..< self.palette.count)]
        self.background = Int.random(in: 1 ... 3)
    }

    /// "Color of the day": a new accent from the palette every day (the same color as kx7 for Android picks).
    static var dailyColor: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.dailyColor") }
        set {
            UserDefaults.standard.set(newValue, forKey: "kx7.dailyColor")
            UserDefaults.standard.set(0, forKey: "kx7.dailyColorDay")
        }
    }

    static var colorOfTheDay: UInt32 {
        let calendar = Calendar.current
        let now = Date()
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        let day = calendar.component(.year, from: now) * 400 + dayOfYear
        return self.palette[(day * 7) % 18]
    }

    /// With "Color of the day" on, takes today's color once a day; true when the accent changed and should be applied.
    public static func takeDailyColorIfNeeded() -> Bool {
        if !self.dailyColor {
            return false
        }
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.component(.year, from: now) * 1000 + (calendar.ordinality(of: .day, in: .year, for: now) ?? 1)
        if UserDefaults.standard.integer(forKey: "kx7.dailyColorDay") == today {
            return false
        }
        UserDefaults.standard.set(today, forKey: "kx7.dailyColorDay")
        self.accentMode = self.accentCustom
        self.customColor = self.colorOfTheDay
        return true
    }

    /// "Black at night": from 22:00 to 7:00 the background is black, then yours comes back (checked when kx7 opens).
    static var nightBlack: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.nightBlack") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.nightBlack") }
    }

    /// Switches the stored background for the time of day; true when it changed and the look should be applied.
    public static func takeNightBlackIfNeeded() -> Bool {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: "kx7.nightSavedBackground") as? Int
        let hour = Calendar.current.component(.hour, from: Date())
        let night = self.nightBlack && (hour >= 22 || hour < 7)
        if night && saved == nil && self.background != 1 {
            let current = self.background
            defaults.set(1, forKey: "kx7.uiBackground")
            defaults.set(current, forKey: "kx7.nightSavedBackground")
            return true
        }
        if !night, let saved {
            defaults.set(saved, forKey: "kx7.uiBackground")
            defaults.removeObject(forKey: "kx7.nightSavedBackground")
            return true
        }
        return false
    }

    /// "My looks": up to 6 saved look codes, newest last (the same list format as kx7 for Android).
    static var myLooks: [String] {
        let stored = UserDefaults.standard.string(forKey: "kx7.myLooks") ?? ""
        return stored.split(separator: ",").map(String.init).filter { $0.count == 12 && $0.hasPrefix("KX7:") }
    }

    /// Saves the current look; false when it is saved already. The oldest goes when there are 6.
    static func saveMyLook() -> Bool {
        var looks = self.myLooks
        let code = self.lookCode
        if looks.contains(code) {
            return false
        }
        looks.append(code)
        while looks.count > 6 {
            looks.removeFirst()
        }
        UserDefaults.standard.set(looks.joined(separator: ","), forKey: "kx7.myLooks")
        return true
    }

    static func removeMyLook(_ code: String) {
        let looks = self.myLooks.filter { $0 != code }
        UserDefaults.standard.set(looks.joined(separator: ","), forKey: "kx7.myLooks")
    }

    /// The accent a look code shows, for its swatch.
    static func lookCodeColor(_ code: String) -> UInt32 {
        let chars = Array(code)
        if chars.count < 11 || chars[4] == "0" {
            return self.discordBlue
        }
        return 0xFF000000 | (UInt32(String(chars[5 ..< 11]), radix: 16) ?? 0x5865F2)
    }

    /// "KX7:" + accent mode + RRGGBB + background + Saved Messages icon, for example KX7:2EF444430.
    static var lookCode: String {
        return "KX7:" + String(self.accentMode) + String(format: "%06X", self.customColor & 0xFFFFFF) + String(self.background) + String(self.savedIcon)
    }

    /// Applies a code made by `lookCode` found anywhere in the text; false if there is none.
    static func applyLookCode(_ text: String) -> Bool {
        let compact = text.uppercased().components(separatedBy: .whitespacesAndNewlines).joined()
        guard let regex = try? NSRegularExpression(pattern: "KX7:([0-2])([0-9A-F]{6})([0-3])([0-2])") else {
            return false
        }
        let ns = compact as NSString
        guard let match = regex.firstMatch(in: compact, range: NSRange(location: 0, length: ns.length)) else {
            return false
        }
        let mode = Int(ns.substring(with: match.range(at: 1))) ?? 0
        let color = UInt32(ns.substring(with: match.range(at: 2)), radix: 16) ?? 0x5865F2
        let background = Int(ns.substring(with: match.range(at: 3))) ?? 0
        let saved = Int(ns.substring(with: match.range(at: 4))) ?? 0
        self.accentMode = mode
        self.customColor = 0xFF000000 | color
        self.background = background
        self.savedIcon = saved
        return true
    }
}

/// The "Ready-made looks" section of kx7 Settings. `applied` re-reads the theme and applies it.
struct KxLooksSection: View {
    let applied: () -> Void
    @State private var result: String?
    @State private var daily = KxTheme.dailyColor
    @State private var nightBlack = KxTheme.nightBlack
    @State private var myLooks = KxTheme.myLooks

    private func chip(_ index: Int) -> some View {
        return Button(action: {
            KxTheme.applyLook(index)
            self.result = KxTheme.lookName(index)
            self.applied()
        }) {
            VStack(spacing: 4) {
                Circle()
                    .fill(Color(KxTheme.uiColor(KxTheme.lookColor(index))))
                    .frame(width: 40, height: 40)
                    .overlay(Circle().stroke(Color.primary.opacity(0.15), lineWidth: 1))
                Text(KxTheme.lookName(index)).font(.system(size: 11)).foregroundColor(.primary).lineLimit(1)
            }
            .frame(width: 64)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        Section(header: Text(mpText("Ready-made looks", "Готовые образы")), footer: Text(mpText(
            "A look sets the accent and the background at once. Save up to 6 of your own looks to switch between them. «Color of the day» picks a new accent every day. Share your look as a code: kx7 on Android and on iPhone can apply it.",
            "Образ ставит акцент и фон сразу. Сохраните до 6 своих образов, чтобы переключаться между ними. «Цвет дня» каждый день ставит новый акцент. Поделитесь своим образом кодом: его примет kx7 и на Android, и на iPhone."))) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(0 ..< KxTheme.lookNames.count, id: \.self) { index in
                        self.chip(index)
                    }
                }
                .padding(.vertical, 6)
            }
            ForEach(Array(self.myLooks.enumerated()), id: \.element) { index, code in
                Button(action: {
                    if KxTheme.applyLookCode(code) {
                        self.result = mpText("My look ", "Мой образ ") + String(index + 1)
                        self.applied()
                    }
                }) {
                    HStack(spacing: 12) {
                        Circle().fill(Color(KxTheme.uiColor(KxTheme.lookCodeColor(code)))).frame(width: 22, height: 22)
                        Text(mpText("My look ", "Мой образ ") + String(index + 1)).foregroundColor(.primary)
                        Spacer()
                        Text(code).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let looks = self.myLooks
                for offset in offsets where offset < looks.count {
                    KxTheme.removeMyLook(looks[offset])
                }
                self.myLooks = KxTheme.myLooks
            }
            Button(mpText("Save my current look", "Сохранить текущий образ")) {
                let saved = KxTheme.saveMyLook()
                self.myLooks = KxTheme.myLooks
                self.result = saved ? mpText("Look saved. Swipe it left to delete.", "Образ сохранён. Смахните влево, чтобы удалить.") : mpText("This look is saved already", "Этот образ уже сохранён")
            }
            Button(mpText("Surprise me", "Удиви меня")) {
                KxTheme.surprise()
                self.result = mpText("New look: ", "Новый образ: ") + String(format: "#%06X", KxTheme.customColor & 0xFFFFFF)
                self.applied()
            }
            Toggle(mpText("Color of the day", "Цвет дня"), isOn: Binding(get: { self.daily }, set: { value in
                self.daily = value
                KxTheme.dailyColor = value
                if KxTheme.takeDailyColorIfNeeded() {
                    self.result = mpText("Today's color: ", "Цвет на сегодня: ") + String(format: "#%06X", KxTheme.customColor & 0xFFFFFF)
                    self.applied()
                }
            }))
            Toggle(mpText("Black at night (22:00–7:00)", "Чёрный фон ночью (22:00–7:00)"), isOn: Binding(get: { self.nightBlack }, set: { value in
                self.nightBlack = value
                KxTheme.nightBlack = value
                if KxTheme.takeNightBlackIfNeeded() {
                    self.applied()
                }
            }))
            Button(mpText("Share my look", "Поделиться образом")) {
                let code = KxTheme.lookCode
                UIPasteboard.general.string = code
                KxWrapped.presentShare([mpText("My kx7 look: ", "Мой образ kx7: ") + code])
            }
            Button(mpText("Apply a code from the clipboard", "Применить код из буфера обмена")) {
                if let text = UIPasteboard.general.string, KxTheme.applyLookCode(text) {
                    self.result = mpText("Look applied", "Образ применён")
                    self.applied()
                } else {
                    self.result = mpText("Copy a kx7 look code first, like KX7:2EF444430", "Сначала скопируйте код образа kx7, например KX7:2EF444430")
                }
            }
            if let result = self.result {
                Text(result).font(.footnote).foregroundColor(.secondary)
            }
        }
    }
}

/// "New in kx7": what this version added, until "Got it".
struct KxWhatsNewSection: View {
    static let version = "1.3"
    @State private var seen = UserDefaults.standard.string(forKey: "kx7.whatsNewSeen") == KxWhatsNewSection.version

    static var text: String {
        return mpText(
            "• Ready-made looks and up to 6 of your own, «Surprise me», «Color of the day», «Black at night» and look codes to share your colors with friends (they work between Android and iPhone)\n• Music: a daily goal with a notification when it is reached, «Week in music» on Mondays and «Month in music» on the 1st, a streak reminder at 20:00, new record notifications, 20 achievements to share as pictures, a calendar of the last 5 weeks, half a year as a grid of days, when you listen and what kind of listener you are, this year by month, listening by day of the week, «New this week», records, recently played tracks, forgotten favorites, an artist's tracks on tap, a quiz with «Who performs it?» questions, colors for the shared pictures, this week against the last one, your top as text, removing a track played by accident, export as a table (CSV), «My year in music» a sleep timer «When this track ends» and a daily time limit for kx7\n• New profile decorations: 6 avatar frames, 9 profile backgrounds, 8 nameplates, 6 name gradients and the «Bubbles», «Music notes», «Fireflies», «Rain» and «Starry sky» effects\n• «Hide my number in Settings» for screenshots and «Ask before calling» against calls by accident; «Hide stories»; «Don't show that I'm typing»",
            "• Готовые образы и до 6 своих, «Удиви меня», «Цвет дня», «Чёрный фон ночью» и коды образа, чтобы делиться цветами с друзьями (работают между Android и iPhone)\n• Музыка: цель на день с уведомлением, когда она взята, «Итоги недели» по понедельникам и «Итоги месяца» первого числа, напоминание о серии в 20:00, уведомления о новых рекордах, 20 достижений с картинками, чтобы делиться, календарь за 5 недель, полгода сеткой дней, когда вы слушаете и какой вы слушатель, год по месяцам, музыка по дням недели, «Новое за неделю», рекорды, недавно игравшие треки, забытые любимые, треки исполнителя по нажатию, викторина с вопросами «Кто исполняет?», цвета картинок, неделя к неделе, топ текстом, удаление случайно включённого трека, выгрузка таблицей (CSV), «Мой год в музыке» таймер сна «Когда закончится этот трек» и лимит времени в kx7 на день\n• Новые украшения профиля: 6 рамок аватарки, 9 фонов профиля, 8 плашек имени, 6 градиентов ника и эффекты «Пузыри», «Ноты», «Светлячки», «Дождь» и «Звёздное небо»\n• «Скрывать мой номер в настройках» для скриншотов и «Спрашивать перед звонком», чтобы не позвонить случайно; «Скрыть истории»; «Не показывать, что я печатаю»")
    }

    var body: some View {
        if !self.seen {
            Section(header: Text(mpText("New in kx7 ", "Новое в kx7 ") + KxWhatsNewSection.version)) {
                Text(KxWhatsNewSection.text).font(.subheadline)
                Button(mpText("Got it", "Понятно")) {
                    UserDefaults.standard.set(KxWhatsNewSection.version, forKey: "kx7.whatsNewSeen")
                    self.seen = true
                }
            }
        }
    }
}
