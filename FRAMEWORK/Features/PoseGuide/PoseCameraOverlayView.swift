import SwiftUI

/// Live viewfinder Pose Guide figure layer: renders the active pose at ~35% opacity using the
/// shared `PoseFigureView` renderer, turns warm amber when live Vision matching succeeds,
/// and supports drag-to-move + pinch-to-scale gestures (plus double-tap to reset).
struct PoseCameraOverlayView: View {
    let pose: Pose
    let isMatched: Bool
    @Binding var offset: CGSize
    @Binding var scale: CGFloat

    @State private var activeDragTranslation: CGSize = .zero
    @State private var activeMagnification: CGFloat = 1.0

    private var combinedOffset: CGSize {
        CGSize(
            width: offset.width + activeDragTranslation.width,
            height: offset.height + activeDragTranslation.height
        )
    }

    private var combinedScale: CGFloat {
        min(max(scale * activeMagnification, 0.45), 2.15)
    }

    var body: some View {
        GeometryReader { geo in
            PoseFigureView(
                pose: pose,
                tint: isMatched ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary,
                opacity: isMatched ? 0.56 : 0.35,
                autoFit: false,
                strokeScale: 1.0
            )
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(combinedScale)
            .offset(combinedOffset)
            .animation(MinimalFilmTheme.springGlass, value: isMatched)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        activeDragTranslation = value.translation
                    }
                    .onEnded { value in
                        let maxX = geo.size.width * 0.42
                        let maxY = geo.size.height * 0.38
                        let nextX = min(max(offset.width + value.translation.width, -maxX), maxX)
                        let nextY = min(max(offset.height + value.translation.height, -maxY), maxY)
                        offset = CGSize(width: nextX, height: nextY)
                        activeDragTranslation = .zero
                    }
                    .simultaneously(
                        with: MagnificationGesture()
                            .onChanged { mag in
                                activeMagnification = mag
                            }
                            .onEnded { mag in
                                scale = min(max(scale * mag, 0.45), 2.15)
                                activeMagnification = 1.0
                            }
                    )
            )
            .onTapGesture(count: 2) {
                HapticsManager.shared.selection()
                withAnimation(MinimalFilmTheme.springGlass) {
                    offset = .zero
                    scale = 1.0
                }
            }
        }
    }
}

/// Floating glass chip displayed below the top camera bar showing the active pose name,
/// match indicator, optional transform reset, and close button.
struct PoseActiveGlassChip: View {
    let poseName: String
    let isMatched: Bool
    let isTransformed: Bool
    let onResetTransform: () -> Void
    let onOpenLibrary: () -> Void
    let onClose: () -> Void

    var body: some View {
        GlassPanelContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button(action: onOpenLibrary) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(isMatched ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.65))
                            .frame(width: 6, height: 6)

                        Text(poseName)
                            .font(MinimalFilmTheme.caption(12.5, weight: .semibold))
                            .foregroundColor(isMatched ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 8)
                    .frame(height: 36)
                }
                .buttonStyle(.plain)

                if isTransformed {
                    Button(action: onResetTransform) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reset pose position")
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 5)
                .accessibilityIdentifier("pose_overlay_close_button")
            }
            .glassCapsule(isActive: isMatched)
        }
        .animation(MinimalFilmTheme.springSubtle, value: isMatched)
    }
}

/// Floating glass hint capsule positioned cleanly above the shutter deck while a Pose Guide is active.
struct PoseHintBanner: View {
    let hintText: String
    let isMatched: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: isMatched ? "checkmark.circle.fill" : "figure.stand")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isMatched ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.82))

            Text(hintText)
                .font(MinimalFilmTheme.caption(12, weight: isMatched ? .semibold : .medium))
                .foregroundColor(isMatched ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassCapsule(isActive: isMatched)
        .animation(MinimalFilmTheme.springSubtle, value: isMatched)
    }
}
