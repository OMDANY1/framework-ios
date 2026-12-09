import SwiftUI

/// Renders the Auto Frame composition suggestion (thin amber frame + floating glass hint pill)
/// and, when enabled via Settings, raw Vision detections (saliency, faces, humans, horizon).
struct AutoFrameOverlayView: View {
    let previewRect: CGRect
    let hintTopInset: CGFloat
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
                let rect = denormalize(normCrop, inside: previewRect)
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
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
                .animation(MinimalFilmTheme.springGlass, value: rect)
            }

            // 3. Subtle Horizon Level Guide when horizon tilt needs correction
            if suggestion.hint == .levelHorizon, let angleDeg = suggestion.horizonAngleDegrees {
                Rectangle()
                    .fill(MinimalFilmTheme.amber.opacity(0.85))
                    .frame(width: min(previewRect.width * 0.42, 160), height: 1.25)
                    .rotationEffect(.degrees(angleDeg))
                    .position(x: previewRect.midX, y: previewRect.midY)
            }

            // 4. Floating Glass Coaching Hint Capsule cleanly below top bar
            VStack(spacing: 6) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(suggestion.isAligned ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.70))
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
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassCapsule(isActive: suggestion.isAligned)
                .animation(MinimalFilmTheme.springSubtle, value: suggestion.hint)

                if showDebugDetections {
                    debugMetricsReadout
                }

                Spacer()
            }
            .padding(.top, hintTopInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Raw Vision Detections Debug Overlay

    private var debugDetectionsLayer: some View {
        let snap = suggestion.rawSnapshot
        return ZStack {
            ForEach(Array(snap.salientBoxes.enumerated()), id: \.offset) { idx, box in
                let r = denormalize(box, inside: previewRect)
                debugBox(rect: r, label: "SAL \(idx + 1)", color: MinimalFilmTheme.textPrimary.opacity(0.75), dash: [5, 4])
            }

            ForEach(Array(snap.humanBoxes.enumerated()), id: \.offset) { idx, box in
                let r = denormalize(box, inside: previewRect)
                debugBox(rect: r, label: "HUMAN \(idx + 1)", color: MinimalFilmTheme.textSecondary, dash: [3, 3])
            }

            ForEach(Array(snap.faceBoxes.enumerated()), id: \.offset) { idx, box in
                let r = denormalize(box, inside: previewRect)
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
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .glassCapsule()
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
