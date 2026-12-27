import Foundation
import UIKit

/// Looks that other kx7 users see (like Nitro's display name styles). There is no kx7 server, so the style travels
/// in the profile bio as a short run of invisible characters: a 4-character prefix, then 8 characters carrying 2 bytes
/// (4 values per character). Byte 0 is the name gradient, byte 1 the profile color + 1, byte 2 the avatar frame and
/// byte 3 the profile background, byte 4 the profile effect, byte 5 the nameplate (`KxDecor`); older kx7 wrote fewer. The same format as kx7 for Android.
public enum KxPublicStyle {
    // Work on Unicode scalars, not Characters: Swift merges zero-width joiners into the neighbouring grapheme.
    private static let digits: [UInt32] = [0x200B, 0x200C, 0x200D, 0x2060]
    private static let prefix: [UInt32] = [0x200D, 0x200C, 0x200D, 0x200C]
    private static let payloadCount = 8
    private static let payloadCountMax = 24

    public static let gradientNames: [(String, String)] = [
        ("Plain", "Обычный"),
        ("Sunset", "Закат"),
        ("Aurora", "Аврора"),
        ("Ocean", "Океан"),
        ("Neon", "Неон"),
        ("Gold", "Золото"),
        ("Rainbow", "Радуга"),
        ("Cyberpunk", "Киберпанк"),
        ("Fire", "Огонь"),
        ("Ice", "Лёд"),
        ("Sakura", "Сакура"),
        ("Toxic", "Токсик"),
        ("Royal", "Королевский"),
        ("Lavender", "Лаванда"),
        ("Mint", "Мята"),
        ("Galaxy", "Галактика"),
        ("Cotton candy", "Сладкая вата"),
        ("Blood moon", "Кровавая луна"),
        ("Electric", "Электрик"),
        ("Chrome", "Хром"),
        ("Peach", "Персик"),
    ]
    private static let gradients: [[UInt32]] = [
        [],
        [0xFF5F6D, 0xFFC371],
        [0x00C9A7, 0x845EC2],
        [0x2193B0, 0x6DD5ED],
        [0xF72585, 0x4CC9F0],
        [0xF7971E, 0xFFD200],
        [0xFF4D4D, 0xFFB84D, 0x4DFF88, 0x4DA6FF, 0xB84DFF],
        [0xFF2A6D, 0x05D9E8],
        [0xFF0000, 0xFFA500, 0xFFE000],
        [0xA1C4FD, 0xE0F7FF, 0x6DD5ED],
        [0xFFB7C5, 0xFF6F91],
        [0x39FF14, 0xB8FF00],
        [0x7F00FF, 0xE100FF, 0xFFD700],
        [0xC471F5, 0xFA71CD],
        [0x43E97B, 0x38F9D7],
        [0x3A1C71, 0xD76D77, 0xFFAF7B],
        [0xFF9FF3, 0x74B9FF],
        [0x8E0E00, 0xFF4B2B],
        [0x0072FF, 0x00F2FE],
        [0x8E9EAB, 0xFFFFFF, 0x8E9EAB],
        [0xFFECD2, 0xFC8F6A],
    ]

    public static func gradientName(_ index: Int) -> String {
        guard index >= 0 && index < gradientNames.count else {
            return gradientNames[0].0
        }
        return mpText(gradientNames[index].0, gradientNames[index].1)
    }

    public static func gradientColors(_ index: Int) -> [UIColor]? {
        guard index > 0 && index < gradients.count else {
            return nil
        }
        return gradients[index].map { rgb in
            UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255.0, green: CGFloat((rgb >> 8) & 0xFF) / 255.0, blue: CGFloat(rgb & 0xFF) / 255.0, alpha: 1.0)
        }
    }

    // MARK: settings

    public static var isSharing: Bool {
        get { return UserDefaults.standard.bool(forKey: "kx7.publicShare") }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicShare") }
    }

    public static var ownGradient: Int {
        get {
            let value = UserDefaults.standard.object(forKey: "kx7.publicGradient") as? Int ?? 1
            return gradientColors(value) != nil ? value : 1
        }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicGradient") }
    }

    // MARK: encoding

    public static func encode(gradient: Int, color: Int = -1, frame: Int = 0, banner: Int = 0, effect: Int = 0, nameplate: Int = 0) -> String {
        var scalars = String.UnicodeScalarView()
        for value in prefix {
            if let scalar = Unicode.Scalar(value) {
                scalars.append(scalar)
            }
        }
        let bytes: [Int]
        if effect > 0 || nameplate > 0 {
            bytes = [gradient & 0xFF, (color + 1) & 0xFF, frame & 0xFF, banner & 0xFF, effect & 0xFF, nameplate & 0xFF]
        } else if frame > 0 || banner > 0 {
            bytes = [gradient & 0xFF, (color + 1) & 0xFF, frame & 0xFF, banner & 0xFF]
        } else {
            bytes = [gradient & 0xFF, (color + 1) & 0xFF]
        }
        for byte in bytes {
            var shift = 6
            while shift >= 0 {
                if let scalar = Unicode.Scalar(digits[(byte >> shift) & 3]) {
                    scalars.append(scalar)
                }
                shift -= 2
            }
        }
        return String(scalars)
    }

    private static func scalars(_ text: String?) -> [UInt32] {
        return (text ?? "").unicodeScalars.map { $0.value }
    }

    /// Start of the last prefix in the scalars, or nil.
    private static func lastPrefix(in values: [UInt32]) -> Int? {
        if values.count < prefix.count {
            return nil
        }
        var i = values.count - prefix.count
        while i >= 0 {
            if Array(values[i ..< i + prefix.count]) == prefix {
                return i
            }
            i -= 1
        }
        return nil
    }

    /// Byte `index` of the hidden part, or 0 when there is none or it is shorter (older kx7).
    public static func decodeByte(about: String?, index: Int) -> Int {
        let values = scalars(about)
        guard let at = lastPrefix(in: values) else {
            return 0
        }
        let start = at + prefix.count + index * 4
        guard values.count >= start + 4 else {
            return 0
        }
        var value = 0
        for i in 0 ..< 4 {
            guard let d = digits.firstIndex(of: values[start + i]) else {
                return 0
            }
            value = (value << 2) | d
        }
        return value
    }

    /// Your avatar frame (`KxDecor.frames`), 0 for none.
    public static var ownFrame: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: "kx7.publicFrame")
            return KxDecor.isValidFrame(value) ? value : 0
        }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicFrame") }
    }

    /// Your profile background (`KxDecor.banners`), 0 for none.
    public static var ownBanner: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: "kx7.publicBanner")
            return KxDecor.isValidBanner(value) ? value : 0
        }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicBanner") }
    }

    /// Your profile effect (`KxDecor.effectNames`), 0 for none.
    public static var ownEffect: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: "kx7.publicEffect")
            return KxDecor.isValidEffect(value) ? value : 0
        }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicEffect") }
    }

    /// Your nameplate (`KxDecor.nameplates`), 0 for none.
    public static var ownNameplate: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: "kx7.publicNameplate")
            return KxDecor.isValidNameplate(value) ? value : 0
        }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicNameplate") }
    }

    private static var knownDecor: [Int64: (Int, Int)] = [:]
    private static var knownEffects: [Int64: (Int, Int)] = [:]

    /// The profile effect kx7 shows for a user (0 = none).
    public static func effectOf(userId: Int64) -> Int {
        colorLock.lock()
        let own = ownIds.contains(userId)
        let known = knownEffects[userId]
        colorLock.unlock()
        return own ? ownEffect : (known?.0 ?? 0)
    }

    /// The nameplate kx7 shows for a user (0 = none).
    public static func nameplateOf(userId: Int64) -> Int {
        colorLock.lock()
        let own = ownIds.contains(userId)
        let known = knownEffects[userId]
        colorLock.unlock()
        return own ? ownNameplate : (known?.1 ?? 0)
    }

    /// The avatar frame kx7 shows for a user (0 = none): yours for your accounts, else from their bio if read.
    public static func frameOf(userId: Int64) -> Int {
        colorLock.lock()
        let own = ownIds.contains(userId)
        let known = knownDecor[userId]
        colorLock.unlock()
        if own {
            return ownFrame
        }
        return known?.0 ?? 0
    }

    /// The profile background kx7 shows for a user (0 = none).
    public static func bannerOf(userId: Int64) -> Int {
        colorLock.lock()
        let own = ownIds.contains(userId)
        let known = knownDecor[userId]
        colorLock.unlock()
        if own {
            return ownBanner
        }
        return known?.1 ?? 0
    }

    /// Your name and profile color (Telegram's color id), or -1 for Telegram's own.
    public static var ownColor: Int {
        get { return UserDefaults.standard.object(forKey: "kx7.publicColor") as? Int ?? -1 }
        set { UserDefaults.standard.set(newValue, forKey: "kx7.publicColor") }
    }

    /// Telegram's seven basic name colors, in its order (red, orange, violet, green, cyan, blue, pink).
    public static let basicColorNames: [(String, String)] = [
        ("Red", "Красный"), ("Orange", "Оранжевый"), ("Violet", "Фиолетовый"), ("Green", "Зелёный"),
        ("Cyan", "Бирюзовый"), ("Blue", "Синий"), ("Pink", "Розовый"),
    ]

    public static func colorName(_ id: Int) -> String {
        if id < 0 {
            return mpText("As in Telegram", "Как в Telegram")
        }
        if id < basicColorNames.count {
            return mpText(basicColorNames[id].0, basicColorNames[id].1)
        }
        return mpText("Color ", "Цвет ") + "\(id + 1)"
    }

    private static let colorLock = NSLock()
    private static var knownColors: [Int64: Int] = [:]
    /// The signed-in accounts' own ids: they show your own color choice.
    private static var ownIds: Set<Int64> = []

    public static func addOwnId(_ id: Int64) {
        colorLock.lock()
        ownIds.insert(id)
        colorLock.unlock()
    }

    /// Remembers the color a user keeps in their bio (from wherever the app has read it).
    public static func remember(userId: Int64, about: String?) {
        let color = decodeColor(about: about)
        let frame = decodeByte(about: about, index: 2)
        let banner = decodeByte(about: about, index: 3)
        let effect = decodeByte(about: about, index: 4)
        let nameplate = decodeByte(about: about, index: 5)
        colorLock.lock()
        knownEffects[userId] = (KxDecor.isValidEffect(effect) ? effect : 0, KxDecor.isValidNameplate(nameplate) ? nameplate : 0)
        knownColors[userId] = color
        knownDecor[userId] = (KxDecor.isValidFrame(frame) ? frame : 0, KxDecor.isValidBanner(banner) ? banner : 0)
        colorLock.unlock()
    }

    /// The kx7 color to show for a user, or nil for Telegram's own. Cheap and thread-safe.
    public static func colorOverride(userId: Int64) -> Int32? {
        colorLock.lock()
        let own = ownIds.contains(userId)
        let known = knownColors[userId]
        colorLock.unlock()
        if own {
            let color = ownColor
            return color >= 0 ? Int32(color) : nil
        }
        if let known = known, known >= 0 {
            return Int32(known)
        }
        return nil
    }

    /// The profile color id hidden in a bio, or -1.
    public static func decodeColor(about: String?) -> Int {
        let values = scalars(about)
        guard let at = lastPrefix(in: values), values.count >= at + prefix.count + payloadCount else {
            return -1
        }
        var value = 0
        for i in 4 ..< 8 {
            guard let d = digits.firstIndex(of: values[at + prefix.count + i]) else {
                return -1
            }
            value = (value << 2) | d
        }
        return value > 0 ? value - 1 : -1
    }

    /// The gradient index hidden in a bio, or 0.
    public static func decodeGradient(about: String?) -> Int {
        let values = scalars(about)
        guard let at = lastPrefix(in: values), values.count >= at + prefix.count + payloadCount else {
            return 0
        }
        var value = 0
        for i in 0 ..< 4 {
            guard let d = digits.firstIndex(of: values[at + prefix.count + i]) else {
                return 0
            }
            value = (value << 2) | d
        }
        return gradientColors(value) != nil ? value : 0
    }

    /// The bio without kx7's hidden part.
    public static func strip(_ about: String?) -> String {
        var values = scalars(about)
        while let at = lastPrefix(in: values) {
            var end = at + prefix.count
            while end < values.count && end < at + prefix.count + payloadCountMax && digits.contains(values[end]) {
                end += 1
            }
            values.removeSubrange(at ..< end)
        }
        var result = String.UnicodeScalarView()
        for value in values {
            if let scalar = Unicode.Scalar(value) {
                result.append(scalar)
            }
        }
        return String(result)
    }

    /// The bio to save: the visible text plus the hidden style when sharing is on.
    public static func withMarker(_ about: String?) -> String {
        let visible = strip(about)
        let color = ownColor
        let frame = ownFrame
        let banner = ownBanner
        let effect = ownEffect
        let nameplate = ownNameplate
        if isSharing || color >= 0 || frame > 0 || banner > 0 || effect > 0 || nameplate > 0 {
            return visible + encode(gradient: isSharing ? ownGradient : 0, color: color, frame: frame, banner: banner, effect: effect, nameplate: nameplate)
        }
        return visible
    }

    // MARK: display

    /// The name drawn with the gradient hidden in the bio, or the name unchanged. The gradient is a pattern color as
    /// wide as the text, so any text renderer that accepts a color shows it.
    public static func styledName(_ name: NSAttributedString, about: String?) -> NSAttributedString {
        guard let colors = gradientColors(decodeGradient(about: about)), name.length > 0 else {
            return name
        }
        let size = name.size()
        let width = max(1.0, ceil(size.width))
        let height = max(1.0, ceil(size.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            let phase = KxTheme.phase
            if phase == 0.0 {
                let cgColors = colors.map { $0.cgColor } as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: nil) {
                    context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: width, y: 0), options: [.drawsAfterEndLocation])
                }
            } else {
                // with "gradients move with the music": the colors run along the name, there and back
                let loop = (colors + colors.reversed().dropFirst()).map { $0.cgColor } as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: loop, locations: nil) {
                    let span = width * 2.0
                    let start = -phase * span
                    context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: start, y: 0), end: CGPoint(x: start + span, y: 0), options: [])
                    context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: start + span, y: 0), end: CGPoint(x: start + span * 2.0, y: 0), options: [])
                }
            }
        }
        let result = NSMutableAttributedString(attributedString: name)
        result.addAttribute(.foregroundColor, value: UIColor(patternImage: image), range: NSRange(location: 0, length: result.length))
        return result
    }
}
