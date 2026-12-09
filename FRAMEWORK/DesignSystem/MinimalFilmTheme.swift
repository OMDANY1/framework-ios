import SwiftUI

// MARK: - FRAMEWORK Design System Tokens (Liquid Glass + Minimal Film Palette)

enum MinimalFilmTheme {
    // MARK: Core Palette (Unchanged Minimal Film colors)
    /// Deep darkroom matte charcoal background (#0E0E0E)
    static let background = Color(hex: 0x0E0E0E)
    /// Solid darkroom surface (#1A1A1A) — also used as Reduce Transparency fallback
    static let surface = Color(hex: 0x1A1A1A)
    /// Subtle control pill fill (#232323)
    static let surfaceSubtle = Color(hex: 0x232323)
    /// Warm archival paper white (#F2EFE9)
    static let textPrimary = Color(hex: 0xF2EFE9)
    /// Muted stone secondary text (#8C8A85)
    static let textSecondary = Color(hex: 0x8C8A85)
    /// Single warm safelight amber accent (#E8A33D) — strictly for active states & shutter ring
    static let amber = Color(hex: 0xE8A33D)
    /// Thin 1px hairline border at 10% white (inner subtle dividers)
    static let border = Color.white.opacity(0.10)
    /// Thin 1px glass hairline border at 15% white (iOS 16–25 glass fallback)
    static let glassBorder = Color.white.opacity(0.15)
    /// Active hairline border in warm amber
    static let borderActive = amber.opacity(0.72)

    // MARK: Geometry & Touch Targets
    static let cornerRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 24
    static let smallRadius: CGFloat = 12
    static let minTouchTarget: CGFloat = 44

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

    // MARK: Motion (Calm, fluid spring curves)
    static let springCalm = Animation.spring(response: 0.36, dampingFraction: 0.85)
    static let springGlass = Animation.spring(response: 0.32, dampingFraction: 0.82)
    static let springSubtle = Animation.spring(response: 0.26, dampingFraction: 0.88)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
