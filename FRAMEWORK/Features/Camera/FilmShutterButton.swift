import SwiftUI

/// Restrained analog rangefinder shutter release button.
/// Gently glows warm amber (#E8A33D) when the frame is aligned.
struct FilmShutterButton: View {
    let isAligned: Bool
    let isCapturing: Bool
    let action: () -> Void

    @State private var isPressed = false
    @State private var glowBreath: Double = 0.28

    var body: some View {
        Button(action: action) {
            ZStack {
                // Restrained safelight amber halo when aligned
                if isAligned {
                    Circle()
                        .fill(MinimalFilmTheme.amber.opacity(glowBreath))
                        .frame(width: 82, height: 82)
                        .blur(radius: 10)
                }

                // Precision machined outer bezel
                Circle()
                    .strokeBorder(
                        isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.85),
                        lineWidth: 2.2
                    )
                    .frame(width: 74, height: 74)

                // Tactile inner shutter cap
                Circle()
                    .fill(isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary)
                    .frame(width: isPressed || isCapturing ? 54 : 60, height: isPressed || isCapturing ? 54 : 60)
                    .animation(MinimalFilmTheme.springSubtle, value: isPressed)
                    .animation(MinimalFilmTheme.springSubtle, value: isCapturing)
                    .animation(MinimalFilmTheme.springCalm, value: isAligned)
            }
            .frame(width: 84, height: 84)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("framework_shutter_button")
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
        .onAppear {
            startCalmBreath(active: isAligned)
        }
        .onChange(of: isAligned) { aligned in
            startCalmBreath(active: aligned)
        }
    }

    private func startCalmBreath(active: Bool) {
        if active {
            glowBreath = 0.16
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                glowBreath = 0.36
            }
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                glowBreath = 0.0
            }
        }
    }
}
