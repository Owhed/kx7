import Foundation
import UIKit

/// Looks that other kx7 users see (like Nitro's display name styles). There is no kx7 server, so the style travels
/// in the profile bio as a short run of invisible characters: a 4-character prefix, then 8 characters carrying 2 bytes
/// (4 values per character). Byte 0 is the name gradient, byte 1 is reserved. The same format as kx7 for Android.
public enum KxPublicStyle {
    // Work on Unicode scalars, not Characters: Swift merges zero-width joiners into the neighbouring grapheme.
    private static let digits: [UInt32] = [0x200B, 0x200C, 0x200D, 0x2060]
    private static let prefix: [UInt32] = [0x200D, 0x200C, 0x200D, 0x200C]
    private static let payloadCount = 8

    public static let gradientNames: [(String, String)] = [
        ("Plain", "Обычный"),
        ("Sunset", "Закат"),
        ("Aurora", "Аврора"),
        ("Ocean", "Океан"),
        ("Neon", "Неон"),
        ("Gold", "Золото"),
        ("Rainbow", "Радуга"),
    ]
    private static let gradients: [[UInt32]] = [
        [],
        [0xFF5F6D, 0xFFC371],
        [0x00C9A7, 0x845EC2],
        [0x2193B0, 0x6DD5ED],
        [0xF72585, 0x4CC9F0],
        [0xF7971E, 0xFFD200],
        [0xFF4D4D, 0xFFB84D, 0x4DFF88, 0x4DA6FF, 0xB84DFF],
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

    public static func encode(gradient: Int) -> String {
        var scalars = String.UnicodeScalarView()
        for value in prefix {
            if let scalar = Unicode.Scalar(value) {
                scalars.append(scalar)
            }
        }
        for byte in [gradient & 0xFF, 0] {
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
            while end < values.count && end < at + prefix.count + payloadCount && digits.contains(values[end]) {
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
        return isSharing ? visible + encode(gradient: ownGradient) : visible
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
            let cgColors = colors.map { $0.cgColor } as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: width, y: 0), options: [.drawsAfterEndLocation])
            }
        }
        let result = NSMutableAttributedString(attributedString: name)
        result.addAttribute(.foregroundColor, value: UIColor(patternImage: image), range: NSRange(location: 0, length: result.length))
        return result
    }
}
