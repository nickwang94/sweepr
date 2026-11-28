import SwiftUI

/// Design tokens shared by every screen. Values follow the approved Monitor comp:
/// neutral grounds, one system-blue accent, state colours only where they carry meaning.
enum Theme {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let s: CGFloat = 12
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let panel: CGFloat = 10
        static let control: CGFloat = 6
    }

    enum Typography {
        static let pageTitle = Font.system(size: 26, weight: .semibold)
        static let sectionTitle = Font.system(size: 15, weight: .semibold)
        static let metricLabel = Font.system(size: 12, weight: .medium)
        static let metricValue = Font.system(size: 26, weight: .regular).monospacedDigit()
        static let metricUnit = Font.system(size: 15, weight: .regular)
        static let detail = Font.system(size: 11.5).monospacedDigit()
        static let body = Font.system(size: 13)
        static let caption = Font.system(size: 11)
    }

    enum Palette {
        static let accent = Color.accentColor
        static let accentSecondary = Color.accentColor.opacity(0.45)
        static let panelFill = Color.primary.opacity(0.035)
        static let panelStroke = Color.primary.opacity(0.09)
        static let hairline = Color.primary.opacity(0.08)
        static let gridLine = Color.primary.opacity(0.06)
        static let track = Color.primary.opacity(0.08)

        static let ok = Color(nsColor: .systemGreen)
        static let warning = Color(nsColor: .systemOrange)
        static let critical = Color(nsColor: .systemRed)
    }

    enum Motion {
        static let standard = Animation.easeOut(duration: 0.2)
    }
}

enum Severity: Int, Comparable {
    case ok, info, warning, critical

    static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rawValue < rhs.rawValue }

    var color: Color {
        switch self {
        case .ok: Theme.Palette.ok
        case .info: .secondary
        case .warning: Theme.Palette.warning
        case .critical: Theme.Palette.critical
        }
    }
}
