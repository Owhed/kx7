import Foundation
import UIKit

/// kx7 language: as Telegram's (0), English (1) or Russian (2).
public enum KxLanguage {
    public static var choice: Int {
        get { return UserDefaults.standard.integer(forKey: "kx7.language") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.language") }
    }

    /// Telegram's own language, kept by the account bridge ("" until it is known).
    public static var telegramLanguage: String {
        get { return UserDefaults.standard.string(forKey: "kx7.telegramLanguage") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.telegramLanguage") }
    }

    public static var isRussian: Bool {
        switch self.choice {
        case 1:
            return false
        case 2:
            return true
        default:
            var lang = self.telegramLanguage
            if lang.isEmpty {
                lang = Locale.preferredLanguages.first ?? "en"
            }
            return ["ru", "uk", "be", "kk"].contains(String(lang.prefix(2)).lowercased())
        }
    }

    public static func name(_ value: Int) -> String {
        switch value {
        case 1: return "English"
        case 2: return "Русский"
        default: return mpText("As in Telegram", "Как в Telegram")
        }
    }
}

/// "Wrapped": a picture of your listening (time, plays, streak, top artists and tracks) to share anywhere.
enum KxWrapped {
    static let cardStyleNames: [(String, String)] = [
        ("Classic", "Классика"), ("My accent", "Мой акцент"), ("Sunset", "Закат"),
        ("Ocean", "Океан"), ("Neon", "Неон"), ("Black", "Чёрный"),
    ]

    /// The colors of the shared pictures: 0 each card's own, then the styles of `cardStyleNames`.
    static var cardStyle: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: "kx7.cardStyle")
            return value >= 0 && value < cardStyleNames.count ? value : 0
        }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.cardStyle") }
    }

    static func cardColors(_ classic: [UIColor]) -> CFArray {
        let colors: [UIColor]
        switch self.cardStyle {
        case 1:
            let accent = KxDecor.color(KxTheme.resolvedAccent & 0xFFFFFF)
            var r: CGFloat = 0.0, g: CGFloat = 0.0, b: CGFloat = 0.0, a: CGFloat = 0.0
            accent.getRed(&r, green: &g, blue: &b, alpha: &a)
            colors = [UIColor(red: r * 0.45, green: g * 0.45, blue: b * 0.45, alpha: 1.0), accent, UIColor(red: r + (1.0 - r) * 0.35, green: g + (1.0 - g) * 0.35, blue: b + (1.0 - b) * 0.35, alpha: 1.0)]
        case 2:
            colors = [KxDecor.color(0xFF5F6D), KxDecor.color(0xFF8E53), KxDecor.color(0xFFC371)]
        case 3:
            colors = [KxDecor.color(0x0F2027), KxDecor.color(0x2C5364), KxDecor.color(0x00B4DB)]
        case 4:
            colors = [KxDecor.color(0x120136), KxDecor.color(0x5865F2), KxDecor.color(0x00F5A0)]
        case 5:
            colors = [KxDecor.color(0x000000), KxDecor.color(0x1E1F22), KxDecor.color(0x3A3C42)]
        default:
            colors = classic
        }
        return colors.map { $0.cgColor } as CFArray
    }

    static func image(snapshot: MusicStatsSnapshot, periodTitle: String, period: Int) -> UIImage {
        let size = CGSize(width: 1080, height: 1920)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let colors = KxWrapped.cardColors([UIColor(red: 0.25, green: 0.27, blue: 0.85, alpha: 1.0), UIColor(red: 0.62, green: 0.22, blue: 0.80, alpha: 1.0), UIColor(red: 0.93, green: 0.30, blue: 0.50, alpha: 1.0)])
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            func draw(_ text: String, _ y: CGFloat, _ font: UIFont, _ alpha: CGFloat = 1.0, x: CGFloat = 90, width: CGFloat = 900) -> CGFloat {
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byTruncatingTail
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: style]
                let height = ceil(font.lineHeight)
                (text as NSString).draw(with: CGRect(x: x, y: y, width: width, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil)
                return y + height
            }
            var y: CGFloat = 140
            y = draw("kx7", y, .systemFont(ofSize: 54, weight: .heavy), 0.9)
            y = draw(mpText("My music · ", "Моя музыка · ") + periodTitle, y + 10, .systemFont(ofSize: 46, weight: .semibold), 0.85)
            y = draw(String(format: "%.1f ", Double(snapshot.listenedMs[period]) / 3_600_000.0) + mpText("hours", "ч"), y + 60, .systemFont(ofSize: 170, weight: .black))
            y = draw(mpTracks(snapshot.trackCount[period]) + " · " + mpText("plays: ", "прослушиваний: ") + "\(snapshot.plays[period])", y + 10, .systemFont(ofSize: 44, weight: .medium), 0.9)
            y = draw("🔥 " + mpText("Days in a row: ", "Дней подряд: ") + "\(snapshot.streakDays)", y + 10, .systemFont(ofSize: 44, weight: .medium), 0.9)
            let unlocked: Int = KxGoals.unlockedCount(snapshot)
            y = draw("🏆 " + mpText("Achievements: ", "Достижения: ") + String(unlocked) + "/" + String(KxGoals.achievements.count), y + 10, .systemFont(ofSize: 44, weight: .medium), 0.9)
            if !snapshot.topArtists.isEmpty {
                y = draw(mpText("Top artists", "Топ исполнителей"), y + 90, .systemFont(ofSize: 52, weight: .bold))
                for (i, artist) in snapshot.topArtists.prefix(5).enumerated() {
                    let row = y + 20
                    _ = draw("\(i + 1)", row, .systemFont(ofSize: 50, weight: .heavy), 0.6, width: 70)
                    _ = draw(artist.name, row, .systemFont(ofSize: 50, weight: .semibold), x: 170, width: 600)
                    y = draw(mpDuration(artist.listenedMs), row + 8, .systemFont(ofSize: 38, weight: .medium), 0.75, x: 780, width: 220)
                }
            }
            if !snapshot.top.isEmpty {
                y = draw(mpText("Top tracks", "Топ треков"), y + 80, .systemFont(ofSize: 52, weight: .bold))
                for (i, track) in snapshot.top.prefix(5).enumerated() {
                    let row = y + 20
                    _ = draw("\(i + 1)", row, .systemFont(ofSize: 46, weight: .heavy), 0.6, width: 70)
                    let title = track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title
                    y = draw(title + (track.artist.isEmpty ? "" : " — " + track.artist), row, .systemFont(ofSize: 44, weight: .medium), x: 170, width: 830)
                }
            }
            _ = draw(mpText("Counted by kx7", "Посчитано в kx7"), size.height - 150, .systemFont(ofSize: 38, weight: .medium), 0.7)
        }
    }

    static func share(snapshot: MusicStatsSnapshot, periodTitle: String, period: Int) {
        let image = self.image(snapshot: snapshot, periodTitle: periodTitle, period: period)
        self.presentShare([image])
    }

    /// "My year in music": a 1080x1920 story card with the year's hours, top artist and track and the records.
    static func yearImage(snapshot s: MusicStatsSnapshot) -> UIImage {
        let size = CGSize(width: 1080, height: 1920)
        let year = Calendar.current.component(.year, from: Date())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let colors = KxWrapped.cardColors([UIColor(red: 0.06, green: 0.05, blue: 0.16, alpha: 1.0), UIColor(red: 0.19, green: 0.17, blue: 0.39, alpha: 1.0), UIColor(red: 0.69, green: 0.23, blue: 0.55, alpha: 1.0)])
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width * 0.4, y: size.height), options: [])
            }
            cg.setFillColor(UIColor.white.withAlphaComponent(0.13).cgColor)
            cg.fillEllipse(in: CGRect(x: size.width * 0.85 - 260, y: size.height * 0.12 - 260, width: 520, height: 520))
            cg.fillEllipse(in: CGRect(x: size.width * 0.1 - 200, y: size.height * 0.7 - 200, width: 400, height: 400))

            func draw(_ text: String, _ y: CGFloat, _ font: UIFont, _ alpha: CGFloat = 1.0, x: CGFloat = 90, width: CGFloat = 900) -> CGFloat {
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byTruncatingTail
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: style]
                let height = ceil(font.lineHeight)
                (text as NSString).draw(with: CGRect(x: x, y: y, width: width, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil)
                return y + height
            }
            let yearIndex = MusicStatsPeriod.year.rawValue
            var y: CGFloat = 130
            y = draw(mpText("My ", "Мой ") + String(year) + mpText(" in music", " год в музыке"), y, .systemFont(ofSize: 64, weight: .bold))
            y = draw(String(format: "%.1f", Double(s.listenedMs[yearIndex]) / 3_600_000.0), y + 30, .systemFont(ofSize: 220, weight: .black))
            y = draw(mpText("hours of music this year", "часов музыки за год"), y, .systemFont(ofSize: 52, weight: .medium), 0.87)
            if let artist = s.topArtists.first {
                y = draw(mpText("ARTIST OF THE YEAR", "ИСПОЛНИТЕЛЬ ГОДА"), y + 90, .systemFont(ofSize: 40, weight: .semibold), 0.67)
                y = draw(artist.name, y + 10, .systemFont(ofSize: 84, weight: .bold))
                y = draw(mpDuration(artist.listenedMs), y + 6, .systemFont(ofSize: 42, weight: .medium), 0.8)
            }
            if let track = s.top.first {
                let title = track.title.isEmpty ? mpText("Unknown track", "Неизвестный трек") : track.title
                y = draw(mpText("TRACK OF THE YEAR", "ТРЕК ГОДА"), y + 70, .systemFont(ofSize: 40, weight: .semibold), 0.67)
                y = draw(title, y + 10, .systemFont(ofSize: 72, weight: .bold))
                let artist = track.artist.isEmpty ? "" : track.artist + " · "
                y = draw(artist + String(track.plays) + "×", y + 6, .systemFont(ofSize: 42, weight: .medium), 0.8)
            }
            let facts: [(String, String)] = [
                (String(s.trackCount[yearIndex]), mpText("different tracks", "разных треков")),
                (String(s.longestStreak), mpText("days in a row, record", "дней подряд, рекорд")),
                (String(s.activeDaysThisYear), mpText("days with music", "дней с музыкой")),
                (String(KxGoals.unlockedCount(s)) + "/" + String(KxGoals.achievements.count), mpText("achievements", "достижений")),
            ]
            let cardWidth: CGFloat = (size.width - 180 - 30) / 2
            let top0 = y + 70
            for (i, fact) in facts.enumerated() {
                let left: CGFloat = 90 + CGFloat(i % 2) * (cardWidth + 30)
                let top: CGFloat = top0 + CGFloat(i / 2) * 230
                let rect = CGRect(x: left, y: top, width: cardWidth, height: 200)
                cg.setFillColor(UIColor.white.withAlphaComponent(0.15).cgColor)
                cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 40).cgPath)
                cg.fillPath()
                _ = draw(fact.0, top + 25, .systemFont(ofSize: 76, weight: .bold), x: left + 40, width: cardWidth - 80)
                _ = draw(fact.1, top + 125, .systemFont(ofSize: 36, weight: .medium), 0.8, x: left + 40, width: cardWidth - 80)
            }
            _ = draw(mpText("Counted by kx7", "Посчитано в kx7"), size.height - 140, .systemFont(ofSize: 38, weight: .medium), 0.67)
        }
    }

    static func shareYear(owner: Int64) {
        MusicStatsStore.shared.snapshot(owner: owner, topPeriod: .year) { snapshot in
            self.presentShare([self.yearImage(snapshot: snapshot)])
        }
    }

    /// The share sheet over whatever is on screen.
    static func presentShare(_ items: [Any]) {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        var top = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) }
            .first?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        guard let top else {
            return
        }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        }
        top.present(controller, animated: true)
    }
}
