import SwiftUI

/// Describes the geometric contour of a `GlassPanel`.
enum GlassPanelShape {
    case capsule
    case circle
    case roundedRect(CGFloat)
}

/// Runtime descriptor of which glass rendering path is selected for given environment inputs.
/// Pure and unit-testable without requiring iOS 26 hardware.
enum GlassRenderPath: Equatable {
    case solidReduceTransparency
    case liquidGlassIOS26
    case materialFallback

    /// True when built with Swift 6.2+ (Xcode 26 SDK) where native `.glassEffect` / `GlassEffectContainer` compile.
    static var compiledWithLiquidGlassSDK: Bool {
        #if compiler(>=6.2)
        return true
        #else
        return false
        #endif
    }

    static func resolve(
        reduceTransparency: Bool,
        isIOS26OrLater: Bool,
        supportsLiquidGlassCompiler: Bool = compiledWithLiquidGlassSDK
    ) -> GlassRenderPath {
        if reduceTransparency {
            return .solidReduceTransparency
        }
        if supportsLiquidGlassCompiler && isIOS26OrLater {
            return .liquidGlassIOS26
        }
        return .materialFallback
    }
}

/// Reusable Liquid Glass container grouping adjacent glass panels on iOS 26+ (`GlassEffectContainer`)
/// while remaining a clean pass-through on iOS 16–25, older Xcode compilers, or Reduce Transparency.
struct GlassPanelContainer<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if reduceTransparency {
            content()
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: spacing) {
                    content()
                }
            } else {
                content()
            }
            #else
            content()
            #endif
        }
    }
}

/// Single reusable glass surface modifier used across every screen in FRAMEWORK:
/// - Accessibility "Reduce Transparency": solid `#1A1A1A` surface with 1px hairline border.
/// - iOS 26+ (compiled with Swift 6.2 / Xcode 26+): native `.glassEffect(...)` with rounded shapes.
/// - iOS 16–25 fallback: `.ultraThinMaterial` + 1px white 15% hairline + soft inner specular highlight.
struct GlassPanel: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.displayScale) private var displayScale

    let shape: GlassPanelShape
    let isActive: Bool
    let isInteractive: Bool

    init(
        shape: GlassPanelShape = .roundedRect(MinimalFilmTheme.cornerRadius),
        isActive: Bool = false,
        isInteractive: Bool = false
    ) {
        self.shape = shape
        self.isActive = isActive
        self.isInteractive = isInteractive
    }

    private var hairline: CGFloat {
        1.0 / max(displayScale, 1.0)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            solidSurface(content, hairline: hairline)
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                liquidGlassSurface(content)
            } else {
                fallbackGlassSurface(content, hairline: hairline)
            }
            #else
            fallbackGlassSurface(content, hairline: hairline)
            #endif
        }
    }

    // MARK: - Accessibility Reduce Transparency -> Solid #1A1A1A

    @ViewBuilder
    private func solidSurface(_ content: Content, hairline: CGFloat) -> some View {
        let borderColor = isActive ? MinimalFilmTheme.borderActive : MinimalFilmTheme.glassBorder
        let lineWidth: CGFloat = isActive ? 1.0 : hairline

        switch shape {
        case .capsule:
            content
                .background(Capsule().fill(MinimalFilmTheme.surface))
                .overlay(Capsule().strokeBorder(borderColor, lineWidth: lineWidth))
        case .circle:
            content
                .background(Circle().fill(MinimalFilmTheme.surface))
                .overlay(Circle().strokeBorder(borderColor, lineWidth: lineWidth))
        case .roundedRect(let radius):
            content
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(MinimalFilmTheme.surface))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(borderColor, lineWidth: lineWidth))
        }
    }

    // MARK: - iOS 26+ Native Liquid Glass

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var resolvedLiquidGlass: Glass {
        let baseGlass: Glass = isActive
            ? Glass.regular.tint(MinimalFilmTheme.amber.opacity(0.22))
            : Glass.regular
        return baseGlass.interactive(isInteractive)
    }

    @available(iOS 26.0, *)
    @ViewBuilder
    private func liquidGlassSurface(_ content: Content) -> some View {
        switch shape {
        case .capsule:
            content
                .glassEffect(resolvedLiquidGlass, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isActive ? MinimalFilmTheme.borderActive : Color.clear, lineWidth: isActive ? 1.0 : 0)
                )
        case .circle:
            content
                .glassEffect(resolvedLiquidGlass, in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(isActive ? MinimalFilmTheme.borderActive : Color.clear, lineWidth: isActive ? 1.0 : 0)
                )
        case .roundedRect(let radius):
            content
                .glassEffect(resolvedLiquidGlass, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(isActive ? MinimalFilmTheme.borderActive : Color.clear, lineWidth: isActive ? 1.0 : 0)
                )
        }
    }
    #endif

    // MARK: - iOS 16–25 Glass Fallback (.ultraThinMaterial + 1px 15% white hairline + soft inner highlight)

    @ViewBuilder
    private func fallbackGlassSurface(_ content: Content, hairline: CGFloat) -> some View {
        let borderColor = isActive ? MinimalFilmTheme.borderActive : MinimalFilmTheme.glassBorder
        let lineWidth: CGFloat = isActive ? 1.0 : hairline
        let innerHighlight = LinearGradient(
            colors: [
                Color.white.opacity(isActive ? 0.24 : 0.18),
                Color.white.opacity(0.05),
                Color.clear
            ],
            startPoint: .top,
            endPoint: .bottom
        )

        switch shape {
        case .capsule:
            content
                .background(
                    Capsule()
                        .fill(Material.ultraThinMaterial)
                        .environment(\.colorScheme, .dark)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(innerHighlight, lineWidth: 1.0)
                        .padding(hairline)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: lineWidth)
                )
        case .circle:
            content
                .background(
                    Circle()
                        .fill(Material.ultraThinMaterial)
                        .environment(\.colorScheme, .dark)
                )
                .overlay(
                    Circle()
                        .strokeBorder(innerHighlight, lineWidth: 1.0)
                        .padding(hairline)
                )
                .overlay(
                    Circle()
                        .strokeBorder(borderColor, lineWidth: lineWidth)
                )
        case .roundedRect(let radius):
            content
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Material.ultraThinMaterial)
                        .environment(\.colorScheme, .dark)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(innerHighlight, lineWidth: 1.0)
                        .padding(hairline)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: lineWidth)
                )
        }
    }
}

extension View {
    func glassPanel(
        _ shape: GlassPanelShape = .roundedRect(MinimalFilmTheme.cornerRadius),
        isActive: Bool = false,
        isInteractive: Bool = false
    ) -> some View {
        modifier(GlassPanel(shape: shape, isActive: isActive, isInteractive: isInteractive))
    }
}
