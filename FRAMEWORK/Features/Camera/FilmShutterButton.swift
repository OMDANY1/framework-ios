import SwiftUI

/// Restrained analog rangefinder shutter release button with floating glass bezel.
/// Gently glows warm amber (#E8A33D) only when the frame is aligned.
struct FilmShutterButton: View {
    let isAligned: Bool
    let isCapturing: Bool
    let action: () -> Void

    @State private var isPressed = false
    @State private var glowBreath: Double = 0.28

    var body: some View {
        Button(action: action) {
            ZStack {
                // Restrained safelight amber halo strictly when aligned
                if isAligned {
                    Circle()
                        .fill(MinimalFilmTheme.amber.opacity(glowBreath))
                        .frame(width: 86, height: 86)
                        .blur(radius: 10)
                }

                // Translucent outer glass housing
                Circle()
                    .fill(Color.clear)
                    .frame(width: 78, height: 78)
                    .glassCircle(isActive: isAligned, isInteractive: true)

                // Precision machined outer bezel ring (amber when aligned, warm white otherwise)
                Circle()
                    .strokeBorder(
                        isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.90),
                        lineWidth: 2.4
                    )
                    .frame(width: 76, height: 76)

                // Tactile inner shutter cap
                Circle()
                    .fill(isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary)
                    .frame(width: isPressed || isCapturing ? 54 : 60, height: isPressed || isCapturing ? 54 : 60)
                    .animation(MinimalFilmTheme.springSubtle, value: isPressed)
                    .animation(MinimalFilmTheme.springSubtle, value: isCapturing)
                    .animation(MinimalFilmTheme.springGlass, value: isAligned)
            }
            .frame(width: 86, height: 86)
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
