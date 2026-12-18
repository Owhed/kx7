import Foundation

/// Privacy switches of kx7 Settings, the same as kx7 for Android.
public enum KxPrivacy {
    /// "Hide my number in Settings": for screenshots, only the last 2 digits stay.
    public static var hidePhone: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.hidePhone") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.hidePhone") }
    }

    /// "Hide stories": the stories strip over the chat list stays empty (read by the chat list, after a restart).
    public static var hideStories: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.hideStories") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.hideStories") }
    }

    /// "Don't show that I'm typing": typing, recording and choosing a sticker are not sent to the chat.
    public static var hideTyping: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.hideTyping") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.hideTyping") }
    }

    /// "Ask before calling": a confirmation before a call starts, against calls by accident.
    public static var confirmCalls: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.confirmCalls") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.confirmCalls") }
    }

    public static func confirmCallTitle(name: String, isVideo: Bool) -> String {
        return (isVideo ? mpText("Video call ", "Видеозвонок: ") : mpText("Call ", "Позвонить: ")) + name + mpText("?", "?")
    }

    public static var callButtonTitle: String {
        return mpText("Call", "Позвонить")
    }

    /// "+7 999 123-45-67" becomes "+• ••• •••-••-67".
    public static func maskPhone(_ formatted: String) -> String {
        let digits = formatted.filter { $0.isASCII && $0.isNumber }.count
        var seen = 0
        var result = ""
        for ch in formatted {
            if ch.isASCII && ch.isNumber {
                seen += 1
                result.append(seen > digits - 2 ? ch : "\u{2022}")
            } else {
                result.append(ch)
            }
        }
        return result
    }

    /// The number as Settings shows it: masked when "Hide my number" is on.
    public static func settingsPhone(_ formatted: String) -> String {
        return self.hidePhone ? self.maskPhone(formatted) : formatted
    }
}
