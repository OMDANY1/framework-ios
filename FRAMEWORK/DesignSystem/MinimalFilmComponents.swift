import SwiftUI

// MARK: - Matte Darkroom Surface (16pt corners, #1A1A1A, 1px 10% white border, no heavy shadows)

struct FilmSurfaceModifier: ViewModifier {
    @Environment(\.displayScale) private var displayScale
    let cornerRadius: CGFloat
    let isActive: Bool

    func body(content: Content) -> some View {
        let hairline = 1.0 / max(displayScale, 1.0)
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(MinimalFilmTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isActive ? MinimalFilmTheme.borderActive : MinimalFilmTheme.border,
                        lineWidth: isActive ? 1.0 : hairline
                    )
            )
    }
}

// MARK: - Viewfinder Translucent Glass Blur Panel (.ultraThinMaterial + 1px border)

struct FilmGlassModifier: ViewModifier {
    @Environment(\.displayScale) private var displayScale
    let cornerRadius: CGFloat
    let isActive: Bool

    func body(content: Content) -> some View {
        let hairline = 1.0 / max(displayScale, 1.0)
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isActive ? MinimalFilmTheme.borderActive : MinimalFilmTheme.border,
                        lineWidth: isActive ? 1.0 : hairline
                    )
            )
    }
}

extension View {
    func filmSurface(cornerRadius: CGFloat = MinimalFilmTheme.cornerRadius, isActive: Bool = false) -> some View {
        modifier(FilmSurfaceModifier(cornerRadius: cornerRadius, isActive: isActive))
    }

    func filmGlass(cornerRadius: CGFloat = MinimalFilmTheme.cornerRadius, isActive: Bool = false) -> some View {
        modifier(FilmGlassModifier(cornerRadius: cornerRadius, isActive: isActive))
    }
}

// MARK: - Calm Primary / Secondary Action Button (16pt continuous radius, no gradients)

struct FilmActionButton: View {
    let title: String
    var icon: String? = nil
    var isPrimary: Bool = true
    var isLoading: Bool = false
    let action: () -> Void

    @State private var isPressed = false

    var body: some View {
        Button {
            HapticsManager.shared.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(isPrimary ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                        .scaleEffect(0.85)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(MinimalFilmTheme.headline(15, weight: .semibold))
            }
            .foregroundColor(isPrimary ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: MinimalFilmTheme.cornerRadius, style: .continuous)
                    .fill(isPrimary ? MinimalFilmTheme.amber : MinimalFilmTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MinimalFilmTheme.cornerRadius, style: .continuous)
                    .strokeBorder(
                        isPrimary ? MinimalFilmTheme.amber : MinimalFilmTheme.border,
                        lineWidth: 1
                    )
            )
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

// MARK: - Darkroom Confirmation Toast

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
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius, isActive: !isError)
    }
}
