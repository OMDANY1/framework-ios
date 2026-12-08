import SwiftUI

// MARK: - Minimal Film Design System Tokens (Calm, Analog, Darkroom)

enum MinimalFilmTheme {
    // MARK: Core Palette
    /// Deep darkroom matte charcoal background (#0E0E0E)
    static let background = Color(hex: 0x0E0E0E)
    /// Elevated matte darkroom surface (#1A1A1A)
    static let surface = Color(hex: 0x1A1A1A)
    /// Subtle control pill fill (#232323)
    static let surfaceSubtle = Color(hex: 0x232323)
    /// Warm archival paper white (#F2EFE9)
    static let textPrimary = Color(hex: 0xF2EFE9)
    /// Muted stone secondary text (#8C8A85)
    static let textSecondary = Color(hex: 0x8C8A85)
    /// Single warm safelight amber accent (#E8A33D) — strictly for active states & shutter
    static let amber = Color(hex: 0xE8A33D)
    /// Thin 1px hairline border at 10% white
    static let border = Color.white.opacity(0.10)
    /// Subtle active border
    static let borderActive = amber.opacity(0.65)

    // MARK: Geometry
    static let cornerRadius: CGFloat = 16
    static let smallRadius: CGFloat = 12

    // MARK: Typography — SF Pro (UI)
    static func title(_ size: CGFloat = 20, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func headline(_ size: CGFloat = 15, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func body(_ size: CGFloat = 14, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func caption(_ size: CGFloat = 12, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    // MARK: Typography — SF Mono (Camera Telemetry: ISO, Shutter, f-stop, EV)
    static func mono(_ size: CGFloat = 12, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    // MARK: Calm Analog Motion
    static let springCalm = Animation.spring(response: 0.34, dampingFraction: 0.86)
    static let springSubtle = Animation.spring(response: 0.28, dampingFraction: 0.90)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
