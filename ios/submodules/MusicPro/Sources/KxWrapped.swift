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
    static func image(snapshot: MusicStatsSnapshot, periodTitle: String, period: Int) -> UIImage {
        let size = CGSize(width: 1080, height: 1920)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.25, green: 0.27, blue: 0.85, alpha: 1.0).cgColor, UIColor(red: 0.62, green: 0.22, blue: 0.80, alpha: 1.0).cgColor, UIColor(red: 0.93, green: 0.30, blue: 0.50, alpha: 1.0).cgColor] as CFArray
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
        let controller = UIActivityViewController(activityItems: [image], applicationActivities: nil)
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
