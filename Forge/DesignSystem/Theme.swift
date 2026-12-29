import SwiftUI
import UIKit

/// Colours, spacing and type. Screens use these names and never raw values.
extension Color {
    private static func dynamic(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(hex: light) : UIColor(hex: dark) })
    }

    static let forgeBackground = dynamic(0x0B0C0E, 0xF3F4F2)
    static let forgeCard = dynamic(0x17191C, 0xFFFFFF)
    static let forgeRaised = dynamic(0x23262B, 0xE9EBE7)
    static let forgeStroke = dynamic(0x2C3036, 0xDDE0DA)
    static let forgeText = dynamic(0xF5F7F2, 0x15170F)
    static let forgeSecondary = dynamic(0xA3A9B0, 0x565C52)
    /// Fills: main buttons, highlighted muscles, ticked sets.
    static let forgeAccent = dynamic(0xC6F135, 0xB4DE2A)
    /// Text and icons on the background. Darker in light mode to stay readable.
    static let forgeAccentText = dynamic(0xC6F135, 0x4B6600)
    static let forgeOnAccent = Color(uiColor: UIColor(hex: 0x12160A))
    static let forgeDanger = dynamic(0xFF6B5E, 0xC2321F)
    // Chart series. Checked for colour-vision deficiency on the dark card colour.
    static let seriesProtein = Color(uiColor: UIColor(hex: 0x86AB22))
    static let seriesCarbs = Color(uiColor: UIColor(hex: 0x4C9BE8))
    static let seriesFat = Color(uiColor: UIColor(hex: 0xE0843A))
    /// The anatomy figure is lit for a dark stage in both themes.
    static let stageTop = Color(uiColor: UIColor(hex: 0x1D2024))
    static let stageBottom = Color(uiColor: UIColor(hex: 0x0D0E10))
    static let stageAccent = Color(uiColor: UIColor(hex: 0xC6F135))
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let radius: CGFloat = 22
    static let smallRadius: CGFloat = 12
}

extension Font {
    /// Big numbers. Based on text styles, so they follow Dynamic Type.
    static let forgeHero = Font.system(.largeTitle, weight: .bold).width(.expanded)
    static let forgeNumber = Font.system(.title2, weight: .bold).width(.expanded)
    static let forgeTitle = Font.system(.title3, weight: .semibold)
    static let forgeLabel = Font.system(.footnote, weight: .medium)
}
