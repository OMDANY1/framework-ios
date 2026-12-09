import SwiftUI

/// Renders the calm Minimal Film Auto Frame composition suggestion (thin amber frame + short hint pill)
/// and, when enabled via the hidden Settings debug toggle, raw Vision detections (saliency, faces, humans, horizon).
struct AutoFrameOverlayView: View {
    let viewportRect: CGRect
    let suggestion: CompositionSuggestion
    let showDebugDetections: Bool

    var body: some View {
        ZStack {
            // 1. Optional Raw Vision Detection Debug Layer (hidden toggle in Settings)
            if showDebugDetections {
                debugDetectionsLayer
            }

            // 2. Thin Amber Suggestion Frame
            if let normCrop = suggestion.suggestedCropRect {
                let rect = denormalize(normCrop, inside: viewportRect)
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(
                            MinimalFilmTheme.amber.opacity(suggestion.isAligned ? 0.92 : 0.80),
                            lineWidth: suggestion.isAligned ? 1.5 : 1.15
                        )

                    ViewfinderCornersShape(armRatio: 0.09)
                        .stroke(
                            MinimalFilmTheme.amber,
                            style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                        )
                }
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .animation(.spring(response: 0.30, dampingFraction: 0.88), value: rect)
            }

            // 3. Subtle Horizon Level Indicator Line when horizon tilt needs correction
            if suggestion.hint == .levelHorizon, let angleDeg = suggestion.horizonAngleDegrees {
                Rectangle()
                    .fill(MinimalFilmTheme.amber.opacity(0.85))
                    .frame(width: min(viewportRect.width * 0.42, 160), height: 1.25)
                    .rotationEffect(.degrees(angleDeg))
                    .position(x: viewportRect.midX, y: viewportRect.midY)
            }

            // 4. Short Coaching Hint Pill (.ultraThinMaterial) near top of viewfinder gate
            VStack(spacing: 6) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(suggestion.isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.65))
                        .frame(width: 6, height: 6)

                    Text(suggestion.hint.displayText)
                        .font(MinimalFilmTheme.mono(11, weight: .semibold))
                        .foregroundColor(suggestion.isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary)

                    if let angle = suggestion.horizonAngleDegrees, suggestion.hint == .levelHorizon {
                        Text(String(format: "%.1f°", angle))
                            .font(MinimalFilmTheme.mono(10, weight: .regular))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .filmGlass(cornerRadius: 12, isActive: suggestion.isAligned)

                if showDebugDetections {
                    debugMetricsReadout
                }

                Spacer()
            }
            .padding(.top, viewportRect.minY + 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Raw Vision Detections Debug Overlay

    private var debugDetectionsLayer: some View {
        let snap = suggestion.rawSnapshot
        return ZStack {
            // Saliency boxes (dashed warm white)
            ForEach(Array(snap.salientBoxes.enumerated()), id: \.offset) { idx, box in
                let r = denormalize(box, inside: viewportRect)
                debugBox(rect: r, label: "SAL \(idx + 1)", color: MinimalFilmTheme.textPrimary.opacity(0.75), dash: [5, 4])
            }

            // Human body boxes (muted stone dashed)
            ForEach(Array(snap.humanBoxes.enumerated()), id: \.offset) { idx, box in
                let r = denormalize(box, inside: viewportRect)
                debugBox(rect: r, label: "HUMAN \(idx + 1)", color: MinimalFilmTheme.textSecondary, dash: [3, 3])
            }

            // Face boxes (crisp warm white solid hairline)
            ForEach(Array(snap.faceBoxes.enumerated()), id: \.offset) { idx, box in
                let r = denormalize(box, inside: viewportRect)
                debugBox(rect: r, label: "FACE \(idx + 1)", color: MinimalFilmTheme.textPrimary, dash: [])
            }
        }
    }

    private func debugBox(rect: CGRect, label: String, color: Color, dash: [CGFloat]) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: dash))

            Text(label)
                .font(MinimalFilmTheme.mono(8.5, weight: .semibold))
                .foregroundColor(MinimalFilmTheme.background)
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(color)
        }
        .frame(width: max(rect.width, 8), height: max(rect.height, 8))
        .position(x: rect.midX, y: rect.midY)
    }

    private var debugMetricsReadout: some View {
        let snap = suggestion.rawSnapshot
        let horizonStr = snap.horizonAngleDegrees.map { String(format: "%+.1f°", $0) } ?? "--"
        let text = String(
            format: "SAL:%d FACE:%d HUM:%d HOR:%@ · %.1fHz %.0fms · %.0f%%",
            snap.salientBoxes.count,
            snap.faceBoxes.count,
            snap.humanBoxes.count,
            horizonStr,
            snap.analysisHz,
            snap.analysisDurationMS,
            suggestion.alignmentScore * 100.0
        )
        return Text(text)
            .font(MinimalFilmTheme.mono(9, weight: .regular))
            .foregroundColor(MinimalFilmTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .filmGlass(cornerRadius: 8)
    }

    private func denormalize(_ norm: CGRect, inside container: CGRect) -> CGRect {
        CGRect(
            x: container.minX + norm.origin.x * container.width,
            y: container.minY + norm.origin.y * container.height,
            width: norm.width * container.width,
            height: norm.height * container.height
        )
    }
}
