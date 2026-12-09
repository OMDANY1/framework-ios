import SwiftUI

/// Minimal analog range slider with warm amber active track, hairline rail, and SF Mono numeric readout.
struct FilmSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var defaultValue: Double = 0
    var formatter: (Double) -> String = { String(format: "%.0f", $0) }
    var onEditingEnded: (() -> Void)? = nil

    @State private var isDragging = false

    private var hasCenterZero: Bool {
        range.lowerBound < 0 && range.upperBound > 0
    }

    private var normalizedValue: CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return CGFloat(min(max((value - range.lowerBound) / span, 0), 1))
    }

    private var normalizedZero: CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return CGFloat(min(max((0 - range.lowerBound) / span, 0), 1))
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(label)
                    .font(MinimalFilmTheme.caption(12, weight: .medium))
                    .foregroundColor(isDragging ? MinimalFilmTheme.textPrimary : MinimalFilmTheme.textSecondary)

                Spacer()

                Text(formatter(value))
                    .font(MinimalFilmTheme.mono(12, weight: .medium))
                    .foregroundColor(abs(value - defaultValue) > 0.001 ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                    .onTapGesture(count: 2) {
                        reset()
                    }
            }

            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let thumbX = normalizedValue * width
                let zeroX = normalizedZero * width

                ZStack(alignment: .leading) {
                    // Track rail
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 2.5)

                    // Active fill (warm amber when dragging or adjusted from default, calm warm white at default)
                    let isAdjusted = isDragging || abs(value - defaultValue) > 0.001
                    let trackColor = isAdjusted ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.45)
                    if hasCenterZero {
                        let startX = min(zeroX, thumbX)
                        let fillW = max(abs(thumbX - zeroX), 2)
                        Capsule()
                            .fill(trackColor)
                            .frame(width: fillW, height: 2.5)
                            .offset(x: startX)
                    } else {
                        Capsule()
                            .fill(trackColor)
                            .frame(width: max(thumbX, 2), height: 2.5)
                    }

                    if hasCenterZero {
                        Rectangle()
                            .fill(MinimalFilmTheme.textSecondary.opacity(0.5))
                            .frame(width: 1, height: 9)
                            .offset(x: zeroX - 0.5)
                    }

                    // Tactile rangefinder thumb knob
                    Circle()
                        .fill(MinimalFilmTheme.textPrimary)
                        .frame(width: isDragging ? 18 : 15, height: isDragging ? 18 : 15)
                        .overlay(
                            Circle()
                                .strokeBorder(isDragging ? MinimalFilmTheme.amber : MinimalFilmTheme.background, lineWidth: 2)
                        )
                        .offset(x: thumbX - (isDragging ? 9 : 7.5))
                        .animation(MinimalFilmTheme.springSubtle, value: isDragging)
                }
                .frame(height: 26)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging { isDragging = true }
                            let ratio = min(max(Double(gesture.location.x / width), 0), 1)
                            var next = range.lowerBound + ratio * (range.upperBound - range.lowerBound)
                            if hasCenterZero {
                                let snap = (range.upperBound - range.lowerBound) * 0.016
                                if abs(next) < snap { next = 0 }
                            }
                            if abs(next - value) > (range.upperBound - range.lowerBound) * 0.02 {
                                HapticsManager.shared.sliderTick()
                            }
                            value = next
                        }
                        .onEnded { _ in
                            isDragging = false
                            onEditingEnded?()
                        }
                )
                .onTapGesture(count: 2) {
                    reset()
                }
            }
            .frame(height: 26)
        }
    }

    private func reset() {
        HapticsManager.shared.selection()
        withAnimation(MinimalFilmTheme.springCalm) {
            value = defaultValue
        }
        onEditingEnded?()
    }
}
