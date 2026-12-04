import UIKit
import SwiftUI

/// One restrained palette per theme, shared by the SwiftUI chrome and the SpriteKit board.
/// Each theme owns a single accent; gold is reserved for stars and rewards.
struct ThemePalette {
    let accent: UIColor
    let accentDeep: UIColor
    let floor: UIColor
    let frame: UIColor
    let skyTop: UIColor
    let skyBottom: UIColor
}

enum Ink {
    static let primary = UIColor(hex: 0x2B2420)
    static let secondary = UIColor(hex: 0x7A6E66)
    static let gold = UIColor(hex: 0xF5B83D)
    static let goldDeep = UIColor(hex: 0xD48A1C)
    static let goldLight = UIColor(hex: 0xFFE7A3)
}

extension MazeTheme {
    var palette: ThemePalette {
        switch self {
        case .animals:
            return ThemePalette(accent: UIColor(hex: 0xE07A4F), accentDeep: UIColor(hex: 0xB55A34),
                                floor: UIColor(hex: 0xF7EDE0), frame: UIColor(hex: 0xE9CFAF),
                                skyTop: UIColor(hex: 0xFCF5EC), skyBottom: UIColor(hex: 0xF3E1CA))
        case .candy:
            return ThemePalette(accent: UIColor(hex: 0xE26A8D), accentDeep: UIColor(hex: 0xB9486B),
                                floor: UIColor(hex: 0xFAEDF1), frame: UIColor(hex: 0xEFCAD6),
                                skyTop: UIColor(hex: 0xFDF3F5), skyBottom: UIColor(hex: 0xF4DCE4))
        case .forest:
            return ThemePalette(accent: UIColor(hex: 0x5E9A6B), accentDeep: UIColor(hex: 0x3F764D),
                                floor: UIColor(hex: 0xEEF2E4), frame: UIColor(hex: 0xCFDDBE),
                                skyTop: UIColor(hex: 0xF5F7EE), skyBottom: UIColor(hex: 0xDEE8D2))
        case .ocean:
            return ThemePalette(accent: UIColor(hex: 0x2F97AE), accentDeep: UIColor(hex: 0x1E7588),
                                floor: UIColor(hex: 0xE7F2F3), frame: UIColor(hex: 0xBFDDE3),
                                skyTop: UIColor(hex: 0xF0F8F8), skyBottom: UIColor(hex: 0xD3E8EC))
        case .clouds:
            return ThemePalette(accent: UIColor(hex: 0x8A79D4), accentDeep: UIColor(hex: 0x6757B3),
                                floor: UIColor(hex: 0xF1EEF9), frame: UIColor(hex: 0xD6CFEE),
                                skyTop: UIColor(hex: 0xF7F5FC), skyBottom: UIColor(hex: 0xE3DEF4))
        case .space:
            return ThemePalette(accent: UIColor(hex: 0x5A68D3), accentDeep: UIColor(hex: 0x3D49AA),
                                floor: UIColor(hex: 0xE9EBF7), frame: UIColor(hex: 0xC9CEEC),
                                skyTop: UIColor(hex: 0xF1F2FA), skyBottom: UIColor(hex: 0xD9DDF2))
        }
    }

    var accent: Color { Color(uiColor: palette.accent) }
    var accentDeep: Color { Color(uiColor: palette.accentDeep) }
    var floorColor: Color { Color(uiColor: palette.floor) }
    var frameColor: Color { Color(uiColor: palette.frame) }
}

extension MazeWallStyle {
    /// Top-face colour of the wall. Chosen for contrast against its theme's floor.
    var color: UIColor {
        switch self {
        case .oak: return UIColor(hex: 0xC48A57)
        case .carrot: return UIColor(hex: 0xA9C978)
        case .marshmallow: return UIColor(hex: 0xEBA9C7)
        case .pudding: return UIColor(hex: 0xF4C860)
        case .mushroom: return UIColor(hex: 0xE89B76)
        case .vine: return UIColor(hex: 0x5C9670)
        case .coral: return UIColor(hex: 0x4A9EC4)
        case .shell: return UIColor(hex: 0xF0A88E)
        case .cloud: return UIColor(hex: 0xAFA3E0)
        case .castle: return UIColor(hex: 0x9DB4DE)
        case .lunar: return UIColor(hex: 0x6B79BD)
        case .galaxy: return UIColor(hex: 0x6E4FA6)
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
    func mixed(with other: UIColor, amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a); other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r+(r2-r)*amount, green: g+(g2-g)*amount, blue: b+(b2-b)*amount, alpha: 1)
    }
}
