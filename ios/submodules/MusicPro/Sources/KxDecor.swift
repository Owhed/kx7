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
        // decorations: a ring with a shape that reaches past the avatar (`ornaments`)
        [0xFFD54F, 0xFFF3C4, 0xC9A227, 0xFFD54F],
        [0xFF9EC7, 0xFFFFFF, 0xFF9EC7],
        [0xFFF59D, 0xFFFFFF, 0xFFF59D],
        [0xB71C1C, 0xFF5252, 0x3E0000, 0xB71C1C],
        [0x7C4DFF, 0x40C4FF, 0x7C4DFF],
        [0xFF3D00, 0xFFC400, 0xFF6D00, 0xFF3D00],
        [0xFF4081, 0xFF80AB, 0xF50057, 0xFF4081],
        // kx7 1.3: aurora, cyberpunk, ocean, lava, pastel, shadow
        [0x00F5A0, 0x00D9F5, 0x7B61FF, 0x00F5A0],
        [0xFF2A6D, 0x05D9E8, 0xFF2A6D],
        [0x0077B6, 0x90E0EF, 0x00B4D8, 0x0077B6],
        [0xFF0000, 0xFF7300, 0x7A0000, 0xFF0000],
        [0xFFB5E8, 0xB5DEFF, 0xC5FFB5, 0xFFF5B5, 0xFFB5E8],
        [0x000000, 0x434343, 0x000000, 0x8E8E8E, 0x000000],
        // kx7 1.5: the shapes above in other colors, then plain rings
        [0x80D8FF, 0xFFFFFF, 0x4FC3F7, 0x80D8FF],
        [0x2B2D31, 0x5C5F66, 0x111214, 0x2B2D31],
        [0xFF80AB, 0xFFD1E6, 0xFF80AB],
        [0x4A148C, 0xE040FB, 0x12005E, 0x4A148C],
        [0xFFC107, 0xFFF8E1, 0xFFC107],
        [0x2979FF, 0x80F0FF, 0x00B0FF, 0x2979FF],
        [0xAA00FF, 0xEA80FC, 0x7C4DFF, 0xAA00FF],
        [0x43E97B, 0xE0FFF4, 0x38F9D7, 0x43E97B],
        [0xFF5F6D, 0xFFC371, 0xD9488B, 0xFF5F6D],
        [0x3A1C71, 0xD76D77, 0x4CC9F0, 0x3A1C71],
    ]

    /// The shape a frame adds outside the ring: 0 none, 1 crown, 2 cat ears, 3 halo, 4 horns, 5 stars, 6 flames, 7 hearts.
    static let ornaments: [Int] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7]

    /// Profile effects: an animation over the profile header. Index 0 is "none".
    public static let effectNames: [(String, String)] = [
        ("None", "Без эффекта"), ("Snow", "Снег"), ("Sparkles", "Искры"), ("Hearts", "Сердечки"),
        ("Confetti", "Конфетти"), ("Embers", "Угольки"), ("Petals", "Лепестки"), ("Bubbles", "Пузыри"),
        ("Music notes", "Ноты"), ("Fireflies", "Светлячки"), ("Rain", "Дождь"), ("Starry sky", "Звёздное небо"),
        ("Autumn leaves", "Осенние листья"), ("Coins", "Монеты"), ("Matrix", "Матрица"), ("Meteors", "Метеоры"),
    ]

    /// Nameplates: a gradient behind the name in lists. Index 0 is "none".
    public static let nameplates: [[UInt32]] = [
        [], [0x5865F2, 0xB45CFF], [0xFF5F6D, 0xFFC371], [0x11998E, 0x38EF7D], [0x2193B0, 0x6DD5ED],
        [0xEE0979, 0xFF6A00], [0x8E2DE2, 0x4A00E0], [0xF7971E, 0xFFD200], [0xFF9A9E, 0xFAD0C4],
        [0x00F5A0, 0x00D9F5], [0xFF2A6D, 0x05D9E8], [0xB76E79, 0xF7D1CD], [0x232526, 0x414345],
        [0xFC466B, 0x3F5EFB], [0xF953C6, 0xB91D73], [0x56AB2F, 0xA8E063], [0xDA4453, 0x89216B],
        [0x0077B6, 0x90E0EF], [0xE11D48, 0xFDA4AF], [0x003B12, 0x39FF14], [0xB45309, 0xFCD34D], [0x7C3AED, 0xDDD6FE], [0x0072FF, 0x00F2FE], [0x3A1C71, 0xD76D77], [0x8E9EAB, 0xEEF2F3],
    ]

    public static let nameplateNames: [(String, String)] = [
        ("None", "Без плашки"), ("Blurple", "Блёрпл"), ("Sunset", "Закат"), ("Mint", "Мята"), ("Sky", "Небо"),
        ("Lava", "Лава"), ("Galaxy", "Галактика"), ("Gold", "Золото"), ("Peach", "Персик"),
        ("Aurora", "Северное сияние"), ("Cyberpunk", "Киберпанк"), ("Rose", "Роза"), ("Midnight", "Полночь"),
        ("Neon", "Неон"), ("Candy", "Конфета"), ("Lime", "Лайм"), ("Wine", "Вино"),
        ("Ocean", "Океан"), ("Cherry", "Вишня"), ("Matrix", "Матрица"), ("Honey", "Мёд"), ("Lavender", "Лаванда"), ("Electric", "Электрик"), ("Dusk", "Сумерки"), ("Silver", "Серебро"),
    ]

    /// The banner "your public photo" (kx7 for Android shows that photo; here the header takes dark colors).
    public static let bannerPhoto = 255

    public static func isValidEffect(_ id: Int) -> Bool {
        return id > 0 && id < effectNames.count
    }

    public static func isValidNameplate(_ id: Int) -> Bool {
        return id > 0 && id < nameplates.count
    }

    public static func effectName(_ id: Int) -> String {
        let name = id >= 0 && id < effectNames.count ? effectNames[id] : effectNames[0]
        return mpText(name.0, name.1)
    }

    public static func nameplateName(_ id: Int) -> String {
        let name = id >= 0 && id < nameplateNames.count ? nameplateNames[id] : nameplateNames[0]
        return mpText(name.0, name.1)
    }

    public static let frameNames: [(String, String)] = [
        ("None", "Без рамки"), ("Neon", "Неон"), ("Rainbow", "Радуга"), ("Fire", "Огонь"), ("Ice", "Лёд"),
        ("Gold", "Золото"), ("Sakura", "Сакура"), ("Toxic", "Токсик"), ("Void", "Бездна"), ("Silver", "Серебро"),
        ("Blood", "Кровь"), ("Crown", "Корона"), ("Cat ears", "Кошачьи ушки"), ("Halo", "Нимб"), ("Horns", "Рожки"),
        ("Stars", "Звёзды"), ("Flames", "Пламя"), ("Hearts", "Сердечки"),
        ("Aurora", "Северное сияние"), ("Cyberpunk", "Киберпанк"), ("Ocean", "Океан"), ("Lava", "Лава"),
        ("Pastel", "Пастель"), ("Shadow", "Тень"),
        ("Ice crown", "Ледяная корона"), ("Black cat", "Чёрный кот"), ("Pink halo", "Розовый нимб"), ("Violet horns", "Фиолетовые рожки"), ("Golden stars", "Золотые звёзды"),
        ("Blue flames", "Синее пламя"), ("Violet hearts", "Фиолетовые сердечки"), ("Mint", "Мята"), ("Sunset", "Закат"), ("Galaxy", "Галактика"),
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
        [0x061A2B, 0x00A389, 0x7BFFD9],
        [0x1A0033, 0xFF2A6D, 0x05D9E8],
        [0x0B2614, 0x2D6A4F, 0x95D5B2],
        [0x5C2E2E, 0xB76E79, 0xF7D1CD],
        [0x1B3A4B, 0x8ECAE6, 0xF1FAFF],
        [0x4A1942, 0xC3447A, 0xFFC2D9],
        [0x3E2723, 0x8B5E3C, 0xE8CBA8],
        [0x2E1065, 0x7C3AED, 0xC4B5FD],
        [0x1A2E05, 0x65A30D, 0xD9F99D],
        [0x4A0010, 0xE11D48, 0xFFB3C6],
        [0x083344, 0x06B6D4, 0xA5F3FC],
        [0x7C3A1D, 0xFB923C, 0xFFE4CC],
        [0x0B1B4D, 0x2563EB, 0xBFDBFE],
        [0x1E293B, 0x64748B, 0xCBD5E1],
        [0x064E3B, 0x34D399, 0xD1FAE5],
        [0x2E0249, 0x9333EA, 0xE9D5FF],
        [0x1A0000, 0x991B1B, 0xFCA5A5],
        [0x4C3D78, 0xB794F4, 0xEDE4FF],
        [0x001A08, 0x0B7A2A, 0x39FF14],
    ]

    public static let bannerNames: [(String, String)] = [
        ("None", "Без фона"), ("Blurple", "Блёрпл"), ("Deep sea", "Глубина"), ("Purple night", "Фиолетовая ночь"),
        ("Crimson", "Багровый"), ("Emerald", "Изумруд"), ("Pink", "Розовый"), ("Golden sunset", "Золотой закат"),
        ("Midnight", "Полночь"), ("Ocean", "Океан"), ("Dusk", "Сумерки"),
        ("Aurora", "Северное сияние"), ("Cyberpunk", "Киберпанк"), ("Forest", "Лес"), ("Rose gold", "Розовое золото"),
        ("Arctic", "Арктика"), ("Berry", "Ягоды"), ("Coffee", "Кофе"), ("Amethyst", "Аметист"), ("Lime", "Лайм"),
        ("Cherry", "Вишня"), ("Turquoise", "Бирюза"), ("Peach", "Персик"), ("Electric", "Электрик"), ("Steel", "Сталь"),
        ("Mint", "Мята"), ("Grape", "Виноград"), ("Blood moon", "Кровавая луна"), ("Lavender", "Лаванда"), ("Matrix", "Матрица"),
    ]

    public static func isValidFrame(_ id: Int) -> Bool {
        return id > 0 && id < frames.count
    }

    public static func isValidBanner(_ id: Int) -> Bool {
        return id > 0 && id < banners.count || id == bannerPhoto
    }

    public static func frameName(_ id: Int) -> String {
        let name = id >= 0 && id < frameNames.count ? frameNames[id] : frameNames[0]
        return mpText(name.0, name.1)
    }

    public static func bannerName(_ id: Int) -> String {
        if id == bannerPhoto {
            return mpText("Your photo", "Своё фото")
        }
        let name = id >= 0 && id < bannerNames.count ? bannerNames[id] : bannerNames[0]
        return mpText(name.0, name.1)
    }

    public static func color(_ rgb: UInt32) -> UIColor {
        return UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255.0, green: CGFloat((rgb >> 8) & 0xFF) / 255.0, blue: CGFloat(rgb & 0xFF) / 255.0, alpha: 1.0)
    }

    /// The background's colors (edge, center, pattern) as 24-bit RGB, or nil.
    public static func bannerColors(_ id: Int) -> [UInt32]? {
        if id == bannerPhoto {
            return banners[8]
        }
        return id > 0 && id < banners.count ? banners[id] : nil
    }

    // MARK: profile effects

    private static func particleImage(_ effect: Int, color: UIColor) -> CGImage? {
        let size = CGSize(width: 16.0, height: 16.0)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let c = context.cgContext
            c.setFillColor(color.cgColor)
            switch effect {
            case 2, 11:
                let path = UIBezierPath()
                for k in 0 ..< 8 {
                    let angle = -CGFloat.pi / 2.0 + CGFloat(k) * CGFloat.pi / 4.0
                    let d: CGFloat = k % 2 == 0 ? 8.0 : 3.0
                    let point = CGPoint(x: 8.0 + cos(angle) * d, y: 8.0 + sin(angle) * d)
                    if k == 0 {
                        path.move(to: point)
                    } else {
                        path.addLine(to: point)
                    }
                }
                path.close()
                c.addPath(path.cgPath)
                c.fillPath()
            case 3:
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 8.0, y: 14.0))
                path.addCurve(to: CGPoint(x: 8.0, y: 5.0), controlPoint1: CGPoint(x: -2.0, y: 8.0), controlPoint2: CGPoint(x: 3.0, y: 0.0))
                path.addCurve(to: CGPoint(x: 8.0, y: 14.0), controlPoint1: CGPoint(x: 13.0, y: 0.0), controlPoint2: CGPoint(x: 18.0, y: 8.0))
                path.close()
                c.addPath(path.cgPath)
                c.fillPath()
            case 4:
                c.fill(CGRect(x: 3.0, y: 6.0, width: 10.0, height: 4.0))
            case 6:
                c.fillEllipse(in: CGRect(x: 2.0, y: 5.0, width: 12.0, height: 6.0))
            case 7:
                c.setStrokeColor(color.cgColor)
                c.setLineWidth(1.2)
                c.strokeEllipse(in: CGRect(x: 2.0, y: 2.0, width: 12.0, height: 12.0))
                c.setFillColor(UIColor.white.withAlphaComponent(0.7).cgColor)
                c.fillEllipse(in: CGRect(x: 4.5, y: 4.5, width: 3.0, height: 3.0))
            case 8:
                let note = NSAttributedString(string: "♪", attributes: [.font: UIFont.systemFont(ofSize: 14.0, weight: .bold), .foregroundColor: color])
                note.draw(at: CGPoint(x: 3.0, y: -1.0))
            case 9:
                c.setFillColor(color.withAlphaComponent(0.25).cgColor)
                c.fillEllipse(in: CGRect(x: 1.0, y: 1.0, width: 14.0, height: 14.0))
                c.setFillColor(color.cgColor)
                c.fillEllipse(in: CGRect(x: 6.0, y: 6.0, width: 4.0, height: 4.0))
            case 10:
                c.fill(CGRect(x: 7.3, y: 1.0, width: 1.4, height: 14.0))
            case 12:
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 1.0, y: 8.0))
                path.addQuadCurve(to: CGPoint(x: 15.0, y: 8.0), controlPoint: CGPoint(x: 8.0, y: 1.0))
                path.addQuadCurve(to: CGPoint(x: 1.0, y: 8.0), controlPoint: CGPoint(x: 8.0, y: 15.0))
                path.close()
                c.addPath(path.cgPath)
                c.fillPath()
            case 13:
                c.setFillColor(KxDecor.color(0xC9A227).cgColor)
                c.fillEllipse(in: CGRect(x: 2.0, y: 2.0, width: 12.0, height: 12.0))
                c.setFillColor(color.cgColor)
                c.fillEllipse(in: CGRect(x: 4.0, y: 4.0, width: 8.0, height: 8.0))
            case 14:
                // half of the cells show a zero, the others a one: each tint draws its own digit
                let digit = NSAttributedString(string: color == .white ? "1" : "0", attributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 13.0, weight: .bold), .foregroundColor: KxDecor.color(0x39FF14)])
                digit.draw(at: CGPoint(x: 4.0, y: 0.0))
            case 15:
                // a streak with a bright head at its lower left end
                c.setStrokeColor(color.withAlphaComponent(0.6).cgColor)
                c.setLineWidth(1.0)
                c.move(to: CGPoint(x: 3.0, y: 14.0))
                c.addLine(to: CGPoint(x: 11.0, y: 1.0))
                c.strokePath()
                c.setFillColor(UIColor.white.cgColor)
                c.fillEllipse(in: CGRect(x: 1.8, y: 12.6, width: 2.6, height: 2.6))
            default:
                c.fillEllipse(in: CGRect(x: 4.0, y: 4.0, width: 8.0, height: 8.0))
            }
        }
        return image.cgImage
    }

    /// An emitter for the profile effect `effect` over an area of `size` (nil for none). Its frame is the area.
    public static func makeEffectLayer(effect: Int, size: CGSize) -> CAEmitterLayer? {
        guard isValidEffect(effect), size.width > 0, size.height > 0 else {
            return nil
        }
        let layer = CAEmitterLayer()
        layer.frame = CGRect(origin: CGPoint(), size: size)
        let rising = effect == 5 || effect == 7 || effect == 8
        layer.emitterShape = .line
        layer.emitterPosition = CGPoint(x: size.width / 2.0, y: rising ? size.height + 8.0 : -8.0)
        layer.emitterSize = CGSize(width: size.width, height: 1.0)
        if effect == 9 || effect == 11 {
            // fireflies and stars are born anywhere over the area, not at an edge
            layer.emitterShape = .rectangle
            layer.emitterPosition = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
            layer.emitterSize = size
        }
        layer.masksToBounds = true
        let palette: [UIColor]
        switch effect {
        case 1: palette = [.white]
        case 2: palette = [.white, color(0xFFF59D)]
        case 3: palette = [color(0xFF4081), color(0xFF80AB)]
        case 4: palette = [color(0x5865F2), color(0xFFD54F), color(0xFF4081), color(0x23A55A), color(0x40C4FF)]
        case 5: palette = [color(0xFF6D00), color(0xFFC400)]
        case 7: palette = [color(0x80D8FF), .white]
        case 8: palette = [color(0xB45CFF), color(0x5865F2), .white]
        case 9: palette = [color(0xE6FF5C), color(0xFFFFB0)]
        case 10: palette = [color(0xB3E5FC)]
        case 11: palette = [.white, color(0xBBDEFB)]
        case 12: palette = [color(0xE65100), color(0xFFB300), color(0xBF360C), color(0x8D6E63)]
        case 13: palette = [color(0xFFE082)]
        case 14: palette = [.white, color(0x39FF14)]
        case 15: palette = [color(0xBBDEFB)]
        default: palette = [color(0xFFB7C5), color(0xFF8FAB)]
        }
        layer.emitterCells = palette.map { tint in
            let cell = CAEmitterCell()
            cell.contents = particleImage(effect, color: tint)
            cell.birthRate = Float(14.0 / Double(palette.count))
            cell.lifetime = Float(size.height / 22.0)
            cell.velocity = 26.0
            cell.velocityRange = 10.0
            cell.emissionLongitude = rising ? -CGFloat.pi / 2.0 : CGFloat.pi / 2.0
            cell.emissionRange = 0.3
            cell.xAcceleration = 0.0
            cell.scale = effect == 1 || effect == 5 ? 0.35 : 0.6
            cell.scaleRange = 0.25
            cell.alphaSpeed = -0.04
            if effect == 9 {
                // fireflies: slow, wandering everywhere, blinking
                cell.velocity = 8.0
                cell.velocityRange = 6.0
                cell.emissionRange = CGFloat.pi * 2.0
                cell.alphaRange = 0.6
                cell.alphaSpeed = -0.12
                cell.lifetime = 8.0
                cell.scale = 0.7
            }
            if effect == 10 {
                // rain: fast and slightly slanted
                cell.velocity = 160.0
                cell.velocityRange = 40.0
                cell.emissionLongitude = CGFloat.pi / 2.0 + 0.15
                cell.emissionRange = 0.02
                cell.lifetime = Float(size.height / 120.0) + 0.5
                cell.birthRate = 30.0
                cell.scale = 0.7
                cell.alphaSpeed = 0.0
            }
            if effect == 11 {
                // starry sky: stars that stay in place, appear and fade
                cell.velocity = 0.0
                cell.velocityRange = 1.0
                cell.emissionRange = CGFloat.pi * 2.0
                cell.birthRate = 5.0
                cell.lifetime = 4.0
                cell.lifetimeRange = 2.0
                cell.alphaRange = 0.5
                cell.alphaSpeed = -0.2
                cell.scale = 0.45
                cell.scaleRange = 0.3
            }
            if effect == 8 {
                cell.scale = 0.8
                cell.spin = 0.3
                cell.spinRange = 0.8
            }
            if effect == 14 {
                // matrix: digits falling straight down
                cell.velocity = 60.0
                cell.velocityRange = 25.0
                cell.emissionRange = 0.0
                cell.lifetime = Float(size.height / 40.0)
                cell.birthRate = 14.0
                cell.scale = 0.75
                cell.scaleRange = 0.1
            }
            if effect == 15 {
                // meteors: a few fast streaks towards the lower left
                cell.velocity = 210.0
                cell.velocityRange = 60.0
                cell.emissionLongitude = CGFloat.pi / 2.0 + 0.55
                cell.emissionRange = 0.0
                cell.lifetime = Float(size.height / 150.0) + 0.4
                cell.birthRate = 2.5
                cell.scale = 1.4
                cell.scaleRange = 0.5
                cell.alphaSpeed = -0.4
            }
            if effect == 4 || effect == 6 || effect == 12 {
                cell.spin = 1.5
                cell.spinRange = 3.0
            }
            if effect == 2 {
                cell.alphaRange = 0.5
            }
            return cell
        }
        return layer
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
    private let ornamentLayer = CAShapeLayer()
    private let ornamentDetail = CAShapeLayer()
    public private(set) var frameId: Int = 0
    private var shownAvatarSize: CGFloat = 0.0
    private var shownSize = CGSize()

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
        self.layer.addSublayer(self.ornamentLayer)
        self.layer.addSublayer(self.ornamentDetail)
        self.isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// How far the frame reaches outside an avatar of this diameter (decorations reach further).
    public static func outset(avatarSize: CGFloat) -> CGFloat {
        return avatarSize * 0.5 * 0.75
    }

    /// Shows the frame `id` (0 hides it) around an avatar of `avatarSize` centered in this view.
    public func update(frameId id: Int, avatarSize: CGFloat) {
        let isSame = id == self.frameId && avatarSize == self.shownAvatarSize && self.bounds.size == self.shownSize
        self.frameId = id
        guard KxDecor.isValidFrame(id) else {
            self.isHidden = true
            return
        }
        self.isHidden = false
        if isSame {
            // a chat lays its avatars out again on every update: the paths and gradients are already there
            return
        }
        self.shownAvatarSize = avatarSize
        self.shownSize = self.bounds.size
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

        let ornament = id < KxDecor.ornaments.count ? KxDecor.ornaments[id] : 0
        let palette = KxDecor.frames[id].map { KxDecor.color($0) }
        let c0 = palette[0]
        let c1 = palette[min(1, palette.count - 1)]
        self.ornamentLayer.frame = self.bounds
        self.ornamentDetail.frame = self.bounds
        self.ornamentLayer.path = nil
        self.ornamentDetail.path = nil
        self.ornamentLayer.fillColor = c0.cgColor
        self.ornamentLayer.strokeColor = nil
        self.ornamentLayer.lineWidth = 0.0
        self.ornamentDetail.fillColor = c1.cgColor
        self.ornamentDetail.strokeColor = nil
        let R = ringRadius
        let cx = center.x
        let cy = center.y
        func point(_ degrees: CGFloat, _ distance: CGFloat) -> CGPoint {
            let a = degrees * CGFloat.pi / 180.0
            return CGPoint(x: cx + cos(a) * distance, y: cy + sin(a) * distance)
        }
        switch ornament {
        case 1:
            let w = R * 1.05
            let h = R * 0.62
            let base = cy - R * 0.86
            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx - w / 2.0, y: base))
            path.addLine(to: CGPoint(x: cx - w / 2.0 - w * 0.06, y: base - h))
            path.addLine(to: CGPoint(x: cx - w / 4.0, y: base - h * 0.55))
            path.addLine(to: CGPoint(x: cx, y: base - h * 1.18))
            path.addLine(to: CGPoint(x: cx + w / 4.0, y: base - h * 0.55))
            path.addLine(to: CGPoint(x: cx + w / 2.0 + w * 0.06, y: base - h))
            path.addLine(to: CGPoint(x: cx + w / 2.0, y: base))
            path.close()
            self.ornamentLayer.path = path.cgPath
            let gems = UIBezierPath()
            for i in -1 ... 1 {
                gems.append(UIBezierPath(arcCenter: CGPoint(x: cx + CGFloat(i) * w * 0.3, y: base - h * 0.22), radius: max(2.0, R * 0.07), startAngle: 0.0, endAngle: CGFloat.pi * 2.0, clockwise: true))
            }
            self.ornamentDetail.path = gems.cgPath
            self.ornamentDetail.fillColor = KxDecor.color(0xE53935).cgColor
        case 2:
            let ears = UIBezierPath()
            let inner = UIBezierPath()
            for side: CGFloat in [-1.0, 1.0] {
                let base = -90.0 + side * 42.0
                ears.move(to: point(base - 24.0, R * 0.9))
                ears.addLine(to: point(-90.0 + side * 30.0, R * 1.62))
                ears.addLine(to: point(base + 24.0, R * 0.9))
                ears.close()
                inner.move(to: point(base - 12.0, R * 1.0))
                inner.addLine(to: point(-90.0 + side * 31.0, R * 1.45))
                inner.addLine(to: point(base + 12.0, R * 1.0))
                inner.close()
            }
            self.ornamentLayer.path = ears.cgPath
            self.ornamentDetail.path = inner.cgPath
            self.ornamentDetail.fillColor = KxDecor.color(0xFF6FA9).cgColor
        case 3:
            let oval = UIBezierPath(ovalIn: CGRect(x: cx - R * 0.62, y: cy - R * 1.32 - R * 0.16, width: R * 1.24, height: R * 0.32))
            self.ornamentLayer.path = oval.cgPath
            self.ornamentLayer.fillColor = nil
            self.ornamentLayer.strokeColor = c1.cgColor
            self.ornamentLayer.lineWidth = stroke * 0.9
        case 4:
            let horns = UIBezierPath()
            for side: CGFloat in [-1.0, 1.0] {
                let b = point(-90.0 + side * 38.0, R * 0.86)
                horns.move(to: CGPoint(x: b.x - R * 0.2, y: b.y + R * 0.04))
                horns.addQuadCurve(to: CGPoint(x: b.x + side * R * 0.42, y: b.y - R * 0.72), controlPoint: CGPoint(x: b.x + side * R * 0.05, y: b.y - R * 0.55))
                horns.addQuadCurve(to: CGPoint(x: b.x + R * 0.2, y: b.y + R * 0.04), controlPoint: CGPoint(x: b.x + side * R * 0.08, y: b.y - R * 0.3))
                horns.close()
            }
            self.ornamentLayer.path = horns.cgPath
        case 5, 7:
            let shapes = UIBezierPath()
            let count = ornament == 5 ? 6 : 5
            for i in 0 ..< count {
                let degrees: CGFloat = ornament == 5 ? -150.0 + CGFloat(i) * 26.0 : -140.0 + CGFloat(i) * 25.0
                let p = point(degrees, R * (ornament == 5 ? (1.18 + 0.1 * CGFloat(i % 2)) : 1.2))
                let size = R * (ornament == 5 ? (i % 2 == 0 ? 0.2 : 0.13) : (i == 2 ? 0.26 : 0.18))
                if ornament == 5 {
                    for k in 0 ..< 8 {
                        let a = -CGFloat.pi / 2.0 + CGFloat(k) * CGFloat.pi / 4.0
                        let d = k % 2 == 0 ? size : size * 0.38
                        let q = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
                        if k == 0 {
                            shapes.move(to: q)
                        } else {
                            shapes.addLine(to: q)
                        }
                    }
                    shapes.close()
                } else {
                    shapes.move(to: CGPoint(x: p.x, y: p.y + size * 0.9))
                    shapes.addCurve(to: CGPoint(x: p.x, y: p.y - size * 0.35), controlPoint1: CGPoint(x: p.x - size * 1.4, y: p.y - size * 0.1), controlPoint2: CGPoint(x: p.x - size * 0.7, y: p.y - size * 1.1))
                    shapes.addCurve(to: CGPoint(x: p.x, y: p.y + size * 0.9), controlPoint1: CGPoint(x: p.x + size * 0.7, y: p.y - size * 1.1), controlPoint2: CGPoint(x: p.x + size * 1.4, y: p.y - size * 0.1))
                    shapes.close()
                }
            }
            self.ornamentLayer.path = shapes.cgPath
            self.ornamentLayer.fillColor = c1.cgColor
        case 6:
            let flames = UIBezierPath()
            for i in 0 ..< 9 {
                let degrees = -90.0 + CGFloat(i - 4) * 22.0
                let length = R * (0.42 + 0.18 * CGFloat(4 - abs(i - 4)) / 4.0)
                let a = degrees * CGFloat.pi / 180.0
                let b = point(degrees, R * 0.95)
                let t = point(degrees, R * 0.95 + length)
                let n = CGPoint(x: -sin(a) * R * 0.13, y: cos(a) * R * 0.13)
                let mid = CGPoint(x: (b.x + t.x) / 2.0, y: (b.y + t.y) / 2.0)
                flames.move(to: CGPoint(x: b.x + n.x, y: b.y + n.y))
                flames.addQuadCurve(to: t, controlPoint: CGPoint(x: mid.x + n.x * 1.2, y: mid.y + n.y * 1.2))
                flames.addQuadCurve(to: CGPoint(x: b.x - n.x, y: b.y - n.y), controlPoint: CGPoint(x: mid.x - n.x * 1.2, y: mid.y - n.y * 1.2))
                flames.close()
            }
            self.ornamentLayer.path = flames.cgPath
        default:
            break
        }
    }
}
