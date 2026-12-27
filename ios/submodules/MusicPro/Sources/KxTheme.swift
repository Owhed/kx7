import Foundation
import UIKit
import QuartzCore

/// kx7 interface colors: the accent (Discord blue, your profile color or any color) and the background.
/// Applied by `MusicProHooks.applyDiscordStyle`.
public enum KxTheme {
    public static let accentDiscord = 0
    public static let accentProfile = 1
    public static let accentCustom = 2

    public static let discordBlue: UInt32 = 0xFF5865F2

    public static let palette: [UInt32] = [
        0xFF5865F2, 0xFF3B82F6, 0xFF0EA5E9, 0xFF06B6D4, 0xFF14B8A6, 0xFF10B981,
        0xFF22C55E, 0xFF84CC16, 0xFFEAB308, 0xFFF59E0B, 0xFFF97316, 0xFFEF4444,
        0xFFE11D48, 0xFFEC4899, 0xFFD946EF, 0xFFA855F7, 0xFF8B5CF6, 0xFF6366F1,
        0xFF78716C, 0xFF64748B, 0xFF9CA3AF, 0xFFFFFFFF, 0xFF7F1D1D, 0xFF1E3A8A
    ]

    public static var accentMode: Int {
        get { return UserDefaults.standard.integer(forKey: "kx7.uiAccentMode") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.uiAccentMode") }
    }

    public static var customColor: UInt32 {
        get {
            let value = UserDefaults.standard.object(forKey: "kx7.uiAccentColor") as? Int ?? Int(discordBlue)
            return UInt32(truncatingIfNeeded: value) | 0xFF000000
        }
        set { UserDefaults.standard.set(Int(newValue), forKey: "kx7.uiAccentColor") }
    }

    /// 0 Discord grey, 1 black, 2 tinted with the accent, 3 the accent itself. Until chosen, an accent of another color
    /// tints the background too.
    public static var background: Int {
        get {
            if let value = UserDefaults.standard.object(forKey: "kx7.uiBackground") as? Int {
                return value
            }
            return self.accentMode == self.accentDiscord ? 0 : 2
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "kx7.uiBackground")
            // a background chosen by hand is the one "Black at night" gives back in the morning
            UserDefaults.standard.removeObject(forKey: "kx7.nightSavedBackground")
        }
    }

    /// 0 the accent color, 1 black, 2 Telegram's blue. Read by AvatarNode.
    public static var savedIcon: Int {
        get { return UserDefaults.standard.integer(forKey: "kx7.savedIcon") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.savedIcon") }
    }

    public static func savedIconName(_ value: Int) -> String {
        switch value {
        case 1: return mpText("Black", "Чёрная")
        case 2: return mpText("Telegram blue", "Голубая Telegram")
        default: return mpText("Accent color", "Цвет акцента")
        }
    }

    /// The accent in use, kept for the Saved Messages icon.
    public static var resolvedAccent: UInt32 {
        get { return UInt32(truncatingIfNeeded: UserDefaults.standard.object(forKey: "kx7.uiResolvedAccent") as? Int ?? 0x5865F2) }
        set { UserDefaults.standard.set(Int(newValue & 0xFFFFFF), forKey: "kx7.uiResolvedAccent") }
    }

    /// Layout: the people row in the header, and whether it sits above or below the folder tabs.
    public static var friendsRow: Bool {
        get { return UserDefaults.standard.object(forKey: "kx7.friendsRow") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.friendsRow") }
    }

    public static var friendsBelowFolders: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.friendsBelowFolders") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.friendsBelowFolders") }
    }

    /// Rounded-square avatars in the chat list and next to messages (read by AvatarNode, after a restart).
    public static var squareAvatars: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.squareAvatars") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.squareAvatars") }
    }

    /// Seconds in the time of messages: 14:05:31 (read by stringForMessageTimestampStatus).
    public static var messageSeconds: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.messageSeconds") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.messageSeconds") }
    }

    /// Gradient names move while music plays.
    public static var musicReactive: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.musicReactive") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.musicReactive") }
    }

    public static var isPulsing: Bool {
        return self.musicReactive && MusicListeningTracker.shared.isPlayingNow
    }

    /// How far gradients are shifted now (0..1, wraps), with a beat-like push every half second.
    public static var phase: CGFloat {
        guard self.isPulsing else {
            return 0.0
        }
        let t = CACurrentMediaTime()
        let beat = 0.5 - 0.5 * cos(t * .pi * 4.0)
        return CGFloat((t * 0.35 + beat * 0.08).truncatingRemainder(dividingBy: 1.0))
    }

    /// Profile info rows order: p phone, a bio, u username, b birthday ("" = Telegram's order).
    public static let profileOrders: [String] = ["", "paub", "aupb", "uabp", "abup", "baup", "ubap"]

    public static var profileOrder: String {
        get { return UserDefaults.standard.string(forKey: "kx7.profileOrder") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.profileOrder") }
    }

    public static func profileOrderName(_ order: String) -> String {
        if order.isEmpty {
            return mpText("As in Telegram", "Как в Telegram")
        }
        return order.map { letter -> String in
            switch letter {
            case "p": return mpText("Phone", "Телефон")
            case "a": return mpText("Bio", "О себе")
            case "u": return mpText("Username", "Имя пользователя")
            default: return mpText("Birthday", "День рождения")
            }
        }.joined(separator: " → ")
    }

    public static func backgroundName(_ value: Int) -> String {
        switch value {
        case 1: return mpText("Black", "Чёрный")
        case 2: return mpText("Accent tint", "С оттенком акцента")
        case 3: return mpText("Full color", "Полностью в цвет")
        default: return mpText("Discord grey", "Серый Discord")
        }
    }

    /// The wallpaper color for the background choice.
    public static func backgroundColor(accent: UInt32) -> UInt32 {
        switch self.background {
        case 1:
            return 0x000000
        case 2:
            let mix: (UInt32) -> UInt32 = { shift in (((accent >> shift) & 0xFF) * 16 + 0x14 * 84) / 100 }
            return (mix(16) << 16) | (mix(8) << 8) | mix(0)
        case 3:
            // the color itself, dark enough for white text
            let r = Double((accent >> 16) & 0xFF), g = Double((accent >> 8) & 0xFF), b = Double(accent & 0xFF)
            let luma = max(0.01, (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0)
            let k = min(0.6, 0.2 / luma)
            return (UInt32(r * k) << 16) | (UInt32(g * k) << 8) | UInt32(b * k)
        default:
            return 0x1A1A1E
        }
    }

    /// The color of buttons and links: lighter on a page of the accent's own color, where it would not be seen.
    public static func controlColor(accent: UInt32) -> UInt32 {
        guard self.background == 3 else {
            return accent
        }
        let mix: (UInt32) -> UInt32 = { shift in (((accent >> shift) & 0xFF) * 55 + 0xFF * 45) / 100 }
        return 0xFF000000 | (mix(16) << 16) | (mix(8) << 8) | mix(0)
    }

    public static func uiColor(_ argb: UInt32) -> UIColor {
        return UIColor(red: CGFloat((argb >> 16) & 0xFF) / 255.0, green: CGFloat((argb >> 8) & 0xFF) / 255.0, blue: CGFloat(argb & 0xFF) / 255.0, alpha: 1.0)
    }

    public static func argb(_ color: UIColor) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let clamp: (CGFloat) -> UInt32 = { UInt32(max(0, min(255, Int($0 * 255)))) }
        return 0xFF000000 | (clamp(r) << 16) | (clamp(g) << 8) | clamp(b)
    }
}
