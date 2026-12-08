import SwiftUI

/// Original FRAMEWORK brand emblem: crisp rangefinder corner frame-lines in warm white
/// with a single safelight amber optical center pip.
struct FrameworkLogoView: View {
    var size: CGFloat = 24
    var showWordmark: Bool = false

    var body: some View {
        HStack(spacing: size * 0.36) {
            ZStack {
                ViewfinderCornersShape(armRatio: 0.30)
                    .stroke(
                        MinimalFilmTheme.textPrimary,
                        style: StrokeStyle(lineWidth: max(1.6, size * 0.08), lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: size, height: size * 0.82)

                Circle()
                    .fill(MinimalFilmTheme.amber)
                    .frame(width: max(4, size * 0.22), height: max(4, size * 0.22))
            }
            .frame(width: size, height: size)

            if showWordmark {
                Text("FRAMEWORK")
                    .font(MinimalFilmTheme.mono(size * 0.52, weight: .semibold))
                    .tracking(2.6)
                    .foregroundColor(MinimalFilmTheme.textPrimary)
            }
        }
    }
}

struct ViewfinderCornersShape: Shape {
    var armRatio: CGFloat = 0.28

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let arm = min(rect.width, rect.height) * armRatio
        // Top-left
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        // Top-right
        p.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        // Bottom-right
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        // Bottom-left
        p.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        return p
    }
}
