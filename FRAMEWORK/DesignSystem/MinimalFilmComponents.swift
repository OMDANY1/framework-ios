import SwiftUI

// MARK: - Convenience Modifiers Routed Through Reusable GlassPanel

extension View {
    func filmSurface(
        cornerRadius: CGFloat = MinimalFilmTheme.cornerRadius,
        isActive: Bool = false
    ) -> some View {
        glassPanel(.roundedRect(cornerRadius), isActive: isActive, isInteractive: false)
    }

    func filmGlass(
        cornerRadius: CGFloat = MinimalFilmTheme.cornerRadius,
        isActive: Bool = false,
        isInteractive: Bool = false
    ) -> some View {
        glassPanel(.roundedRect(cornerRadius), isActive: isActive, isInteractive: isInteractive)
    }

    func glassCapsule(isActive: Bool = false, isInteractive: Bool = false) -> some View {
        glassPanel(.capsule, isActive: isActive, isInteractive: isInteractive)
    }

    func glassCircle(isActive: Bool = false, isInteractive: Bool = false) -> some View {
        glassPanel(.circle, isActive: isActive, isInteractive: isInteractive)
    }
}

// MARK: - Primary / Secondary Action Button (Warm Paper White CTA, Glass Secondary, Amber Strictly for Active State)

struct FilmActionButton: View {
    let title: String
    var icon: String? = nil
    var isPrimary: Bool = true
    var isActive: Bool = false
    var isLoading: Bool = false
    let action: () -> Void

    @State private var isPressed = false

    private var labelColor: Color {
        if isActive {
            return MinimalFilmTheme.amber
        }
        return isPrimary ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary
    }

    var body: some View {
        Button {
            HapticsManager.shared.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(labelColor)
                        .scaleEffect(0.85)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(MinimalFilmTheme.headline(15, weight: .semibold))
            }
            .foregroundColor(labelColor)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .modifier(ActionButtonSurfaceModifier(isPrimary: isPrimary, isActive: isActive))
            .opacity(isPressed ? 0.88 : 1.0)
            .scaleEffect(isPressed ? 0.985 : 1.0)
            .animation(MinimalFilmTheme.springSubtle, value: isPressed)
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

private struct ActionButtonSurfaceModifier: ViewModifier {
    let isPrimary: Bool
    let isActive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isActive {
            content
                .glassCapsule(isActive: true, isInteractive: true)
        } else if isPrimary {
            content
                .background(
                    Capsule()
                        .fill(MinimalFilmTheme.textPrimary)
                )
        } else {
            content
                .glassCapsule(isActive: false, isInteractive: true)
        }
    }
}

// MARK: - Floating Glass Confirmation Toast

struct FilmToastBanner: View {
    let message: String
    var isError: Bool = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: isError ? "exclamationmark.circle" : "checkmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(isError ? MinimalFilmTheme.textPrimary : MinimalFilmTheme.amber)

            Text(message)
                .font(MinimalFilmTheme.caption(13, weight: .medium))
                .foregroundColor(MinimalFilmTheme.textPrimary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassCapsule(isActive: !isError)
    }
}
