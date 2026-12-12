import Foundation
import UIKit

/// kx7's Discord-like profile decorations that other kx7 users see: an avatar frame (Discord's avatar decorations) and
/// a profile background (Discord's profile themes). They travel in the bio's hidden part (`KxPublicStyle`): byte 2 is
/// the frame, byte 3 the background, 0 meaning none. The presets are the same, in the same order, as kx7 for Android
/// (KxDecor.java): append, never reorder.
public enum KxDecor {
    /// Avatar frames: colors swept around the ring. Index 0 is "none".
    public static let frames: [[UInt32]] = [
        [],
        [0x5865F2, 0x00D4FF, 0xB45CFF, 0x5865F2],
        [0xFF4D4D, 0xFFB84D, 0xFFF04D, 0x4DFF88, 0x4DB8FF, 0xB84DFF, 0xFF4D4D],
        [0xFF3D00, 0xFFB300, 0xFF6D00, 0xFFEA00, 0xFF3D00],
        [0x80F0FF, 0xFFFFFF, 0x4FC3F7, 0xE1F5FE, 0x80F0FF],
        [0xFFD54F, 0xFFF8E1, 0xC9A227, 0xFFE082, 0xFFD54F],
        [0xFF5FA2, 0xFFB3D1, 0xC86BFA, 0xFF5FA2],
        [0x39FF14, 0xB2FF59, 0x00E676, 0x39FF14],
        [0x7C4DFF, 0x1A1A2E, 0xE040FB, 0x1A1A2E, 0x7C4DFF],
        [0xFFFFFF, 0xB0B0B0, 0xFFFFFF, 0x707070, 0xFFFFFF],
        [0xF23F43, 0x2B0A0B, 0xF23F43, 0x2B0A0B, 0xF23F43],
    ]

    public static let frameNames: [(String, String)] = [
        ("None", "Без рамки"), ("Neon", "Неон"), ("Rainbow", "Радуга"), ("Fire", "Огонь"), ("Ice", "Лёд"),
        ("Gold", "Золото"), ("Sakura", "Сакура"), ("Toxic", "Токсик"), ("Void", "Бездна"), ("Silver", "Серебро"),
        ("Blood", "Кровь"),
    ]

    /// Profile backgrounds: edge, center and pattern colors of the profile header. Index 0 is "none".
    public static let banners: [[UInt32]] = [
        [],
        [0x3B3FA8, 0x5865F2, 0x8C93FF],
        [0x0F2027, 0x2C5364, 0x6DD5FA],
        [0x41295A, 0x8E2DE2, 0xE0B3FF],
        [0x7A1F1F, 0xE52D27, 0xFFB199],
        [0x134E2A, 0x1DB954, 0xB7F5C9],
        [0x8A2D52, 0xFF6FA9, 0xFFD1E6],
        [0x7F4A00, 0xF7B733, 0xFFE6A8],
        [0x0B0B0F, 0x2B2D31, 0x80848E],
        [0x0E3A5B, 0x00B4DB, 0xB3F0FF],
        [0x3A1C71, 0xD76D77, 0xFFAF7B],
    ]

    public static let bannerNames: [(String, String)] = [
        ("None", "Без фона"), ("Blurple", "Блёрпл"), ("Deep sea", "Глубина"), ("Purple night", "Фиолетовая ночь"),
        ("Crimson", "Багровый"), ("Emerald", "Изумруд"), ("Pink", "Розовый"), ("Golden sunset", "Золотой закат"),
        ("Midnight", "Полночь"), ("Ocean", "Океан"), ("Dusk", "Сумерки"),
    ]

    public static func isValidFrame(_ id: Int) -> Bool {
        return id > 0 && id < frames.count
    }

    public static func isValidBanner(_ id: Int) -> Bool {
        return id > 0 && id < banners.count
    }

    public static func frameName(_ id: Int) -> String {
        let name = id >= 0 && id < frameNames.count ? frameNames[id] : frameNames[0]
        return mpText(name.0, name.1)
    }

    public static func bannerName(_ id: Int) -> String {
        let name = id >= 0 && id < bannerNames.count ? bannerNames[id] : bannerNames[0]
        return mpText(name.0, name.1)
    }

    public static func color(_ rgb: UInt32) -> UIColor {
        return UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255.0, green: CGFloat((rgb >> 8) & 0xFF) / 255.0, blue: CGFloat(rgb & 0xFF) / 255.0, alpha: 1.0)
    }

    /// The background's colors (edge, center, pattern) as 24-bit RGB, or nil.
    public static func bannerColors(_ id: Int) -> [UInt32]? {
        return isValidBanner(id) ? banners[id] : nil
    }
}

/// A frame drawn around an avatar: a ring of the preset's colors swept around it, with a soft glow. Put it over the
/// avatar with the same center; it draws `outset` points outside the avatar's frame.
public final class KxFrameView: UIView {
    private let gradientLayer = CAGradientLayer()
    private let glowLayer = CAGradientLayer()
    private let ringMask = CAShapeLayer()
    private let glowMask = CAShapeLayer()
    private let innerLine = CAShapeLayer()
    public private(set) var frameId: Int = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear
        for layer in [self.glowLayer, self.gradientLayer] {
            layer.type = .conic
            layer.startPoint = CGPoint(x: 0.5, y: 0.5)
            layer.endPoint = CGPoint(x: 0.5, y: 0.0)
            self.layer.addSublayer(layer)
        }
        self.glowLayer.opacity = 0.3
        self.ringMask.fillColor = UIColor.clear.cgColor
        self.ringMask.strokeColor = UIColor.black.cgColor
        self.glowMask.fillColor = UIColor.clear.cgColor
        self.glowMask.strokeColor = UIColor.black.cgColor
        self.gradientLayer.mask = self.ringMask
        self.glowLayer.mask = self.glowMask
        self.innerLine.fillColor = UIColor.clear.cgColor
        self.innerLine.strokeColor = UIColor(white: 1.0, alpha: 0.55).cgColor
        self.layer.addSublayer(self.innerLine)
        self.isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// How far the frame reaches outside an avatar of this diameter.
    public static func outset(avatarSize: CGFloat) -> CGFloat {
        let stroke = max(2.0, avatarSize * 0.5 * 0.13)
        return stroke * 2.1
    }

    /// Shows the frame `id` (0 hides it) around an avatar of `avatarSize` centered in this view.
    public func update(frameId id: Int, avatarSize: CGFloat) {
        self.frameId = id
        guard KxDecor.isValidFrame(id) else {
            self.isHidden = true
            return
        }
        self.isHidden = false
        let colors = KxDecor.frames[id].map { KxDecor.color($0).cgColor }
        self.gradientLayer.colors = colors
        self.glowLayer.colors = colors
        self.gradientLayer.frame = self.bounds
        self.glowLayer.frame = self.bounds

        let radius = avatarSize / 2.0
        let stroke = max(2.0, radius * 0.13)
        let ringRadius = radius + stroke / 2.0 + max(1.0, radius * 0.03)
        let center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        let path = UIBezierPath(arcCenter: center, radius: ringRadius, startAngle: 0.0, endAngle: CGFloat.pi * 2.0, clockwise: true).cgPath
        self.ringMask.frame = self.bounds
        self.ringMask.path = path
        self.ringMask.lineWidth = stroke
        self.glowMask.frame = self.bounds
        self.glowMask.path = path
        self.glowMask.lineWidth = stroke * 2.2
        let lineWidth = max(1.0, stroke * 0.18)
        self.innerLine.frame = self.bounds
        self.innerLine.lineWidth = lineWidth
        self.innerLine.path = UIBezierPath(arcCenter: center, radius: ringRadius - stroke / 2.0 + lineWidth / 2.0, startAngle: 0.0, endAngle: CGFloat.pi * 2.0, clockwise: true).cgPath
    }
}
