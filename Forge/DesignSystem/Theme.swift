import SwiftUI
import UIKit

/// Colours, spacing and type. Screens use these names and never raw values.
extension Color {
    private static func dynamic(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(hex: light) : UIColor(hex: dark) })
    }
    /// For quiet text and thin lines: with "Increase Contrast" on the iPhone they step forward.
    private static func quiet(_ dark: UInt32, _ light: UInt32, strong: (dark: UInt32, light: UInt32)) -> Color {
        Color(uiColor: UIColor {
            let isStrong = $0.accessibilityContrast == .high
            return $0.userInterfaceStyle == .light ? UIColor(hex: isStrong ? strong.light : light) : UIColor(hex: isStrong ? strong.dark : dark)
        })
    }
    /// Light on dark, or shade on light: `white` and `black` are their strengths.
    private static func edge(_ white: Double, _ black: Double) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(white: 0, alpha: $0.accessibilityContrast == .high ? max(0.45, black) : black) : UIColor(white: 1, alpha: $0.accessibilityContrast == .high ? max(0.4, white) : white) })
    }

    static let forgeBackground = dynamic(0x08090B, 0xF1F3F0)
    /// The light that falls on a screen from above.
    static let forgeGlow = dynamic(0x1B2025, 0xFFFFFF)
    /// A card goes from `forgeCardTop` down to `forgeCard`.
    static let forgeCard = dynamic(0x131518, 0xFFFFFF)
    static let forgeCardTop = dynamic(0x1B1E22, 0xFFFFFF)
    static let forgeCardMain = dynamic(0x22272C, 0xFFFFFF)
    static let forgeCardLit = dynamic(0x22281B, 0xF8FCEB)
    /// What lies on a card: fields, buttons, rows.
    static let forgeRaised = dynamic(0x24282D, 0xE8EBE6)
    /// What is pressed into a card: number panels, tracks of bars.
    static let forgeSunken = dynamic(0x0E1012, 0xF4F6F2)
    static let forgeTrack = quiet(0x272B30, 0xE2E5DF, strong: (0x4A5058, 0xB9BEB4))
    static let forgeStroke = quiet(0x2A2E33, 0xDDE0DA, strong: (0x6B727A, 0x8A9084))
    static let forgeHairline = edge(0.075, 0.07)
    static let forgeTopEdge = edge(0.16, 0.05)
    /// Lines of the scale that the value has not reached.
    static let forgeTick = quiet(0x444B53, 0xB4BAB0, strong: (0x8A929B, 0x6A7065))
    static let forgeText = dynamic(0xF4F6F1, 0x15170F)
    static let forgeSecondary = quiet(0x9BA2AA, 0x565C52, strong: (0xCDD2D8, 0x33382F))
    /// Fills: main buttons, highlighted muscles, ticked sets.
    static let forgeAccent = dynamic(0xC6F135, 0xB4DE2A)
    /// Text and icons on the background. Darker in light mode to stay readable.
    static let forgeAccentText = dynamic(0xC6F135, 0x4B6600)
    static let forgeAccentTop = dynamic(0xD0F84A, 0xC4EC42)
    static let forgeAccentBottom = dynamic(0xBCE52E, 0xAED822)
    static let forgeOnAccent = Color(uiColor: UIColor(hex: 0x12160A))
    static let forgeWarning = dynamic(0xFFB547, 0x8A5200)
    static let forgeDanger = dynamic(0xFF6B5E, 0xC2321F)
    // Chart series. Checked for colour-vision deficiency on the dark card colour.
    static let seriesProtein = dynamic(0xC6F135, 0x86AB22)
    static let seriesCarbs = Color(uiColor: UIColor(hex: 0x4C9BE8))
    static let seriesFat = Color(uiColor: UIColor(hex: 0xE0843A))
    /// The anatomy figure is lit for a dark stage in both themes.
    static let stageTop = Color(uiColor: UIColor(hex: 0x1C2126))
    static let stageBottom = Color(uiColor: UIColor(hex: 0x0B0D0F))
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
    static let radius: CGFloat = 24
    /// Buttons and panels.
    static let control: CGFloat = 16
    static let smallRadius: CGFloat = 13
}

extension Font {
    /// Big numbers. Based on text styles, so they follow Dynamic Type.
    static let forgeHero = Font.system(.largeTitle, weight: .bold).width(.expanded)
    static let forgeNumber = Font.system(.title2, weight: .bold).width(.expanded)
    /// Values in rows and small tiles.
    static let forgeValue = Font.system(.headline, weight: .semibold).width(.expanded)
    /// The name of a screen or of today's workout.
    static let forgeScreen = Font.system(.title, weight: .bold)
    static let forgeTitle = Font.system(.headline, weight: .semibold)
    static let forgeLabel = Font.system(.footnote, weight: .medium)
}
