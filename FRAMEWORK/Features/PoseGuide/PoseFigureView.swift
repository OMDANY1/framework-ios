import SwiftUI

/// Stylized, soft translucent human figure renderer built purely with SwiftUI `Shape` / `Path`
/// from the 19 normalized Vision body-pose joints (rounded limbs, tapered torso, simple faceless head).
/// Reused identically for Pose Library thumbnails, Copy-a-Pose previews, and the live Camera overlay.
struct PoseFigureView: View {
    let figures: [[PoseJointName: PosePoint]]
    var tint: Color = MinimalFilmTheme.textPrimary
    /// Overall uniform opacity of the composited figure silhouette (~0.35 on live viewfinder).
    var opacity: Double = 0.36
    /// When true (thumbnails / preview cards), auto-fits and centers the figure(s) cleanly inside bounds.
    var autoFit: Bool = false
    /// Relative stroke/limb weight multiplier (allows crisp scaling in compact thumbnails).
    var strokeScale: CGFloat = 1.0

    init(
        pose: Pose,
        tint: Color = MinimalFilmTheme.textPrimary,
        opacity: Double = 0.36,
        autoFit: Bool = false,
        strokeScale: CGFloat = 1.0
    ) {
        self.figures = pose.allFigures
        self.tint = tint
        self.opacity = opacity
        self.autoFit = autoFit
        self.strokeScale = strokeScale
    }

    init(
        figures: [[PoseJointName: PosePoint]],
        tint: Color = MinimalFilmTheme.textPrimary,
        opacity: Double = 0.36,
        autoFit: Bool = false,
        strokeScale: CGFloat = 1.0
    ) {
        self.figures = figures
        self.tint = tint
        self.opacity = opacity
        self.autoFit = autoFit
        self.strokeScale = strokeScale
    }

    var body: some View {
        GeometryReader { geo in
            let fitted = autoFit ? Self.fitFigures(figures, padding: 0.11) : figures

            ZStack {
                ForEach(Array(fitted.enumerated()), id: \.offset) { _, joints in
                    SingleHumanSilhouette(
                        joints: joints,
                        tint: tint,
                        canvasSize: geo.size,
                        strokeScale: strokeScale
                    )
                }
            }
            // Compositing group guarantees overlapping torso, head, and rounded limbs share
            // one uniform translucent opacity without dark double-blended smudges at joints.
            .compositingGroup()
            .opacity(opacity)
        }
        .allowsHitTesting(false)
    }

    /// Normalizes one or more figures together into a padded, aspect-preserving unit box
    /// so thumbnails always appear centered and gracefully framed.
    static func fitFigures(
        _ figures: [[PoseJointName: PosePoint]],
        padding: Double = 0.11
    ) -> [[PoseJointName: PosePoint]] {
        let allPoints = figures.flatMap { $0.values }
        guard !allPoints.isEmpty else { return figures }

        var minX = 1.0
        var maxX = 0.0
        var minY = 1.0
        var maxY = 0.0
        for p in allPoints {
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
            minY = min(minY, p.y)
            maxY = max(maxY, p.y)
        }

        // Expand slightly for head top & limb thickness
        minY = max(0.0, minY - 0.045)
        maxY = min(1.0, maxY + 0.03)
        minX = max(0.0, minX - 0.04)
        maxX = min(1.0, maxX + 0.04)

        let spanX = max(maxX - minX, 0.18)
        let spanY = max(maxY - minY, 0.25)
        let targetSpan = max(0.2, 1.0 - padding * 2.0)
        let scale = min(targetSpan / spanX, targetSpan / spanY)

        let midX = (minX + maxX) * 0.5
        let midY = (minY + maxY) * 0.5

        return figures.map { map in
            var next: [PoseJointName: PosePoint] = [:]
            next.reserveCapacity(map.count)
            for (k, v) in map {
                let nx = 0.5 + (v.x - midX) * scale
                let ny = 0.5 + (v.y - midY) * scale
                next[k] = PosePoint(
                    x: min(max(nx, 0.04), 0.96),
                    y: min(max(ny, 0.04), 0.96)
                )
            }
            return next
        }
    }
}

// MARK: - Single Stylized Human Silhouette (SwiftUI Shapes & Paths)

private struct SingleHumanSilhouette: View {
    let joints: [PoseJointName: PosePoint]
    let tint: Color
    let canvasSize: CGSize
    let strokeScale: CGFloat

    private func pt(_ joint: PoseJointName) -> CGPoint? {
        guard let p = joints[joint] else { return nil }
        return CGPoint(x: p.x * canvasSize.width, y: p.y * canvasSize.height)
    }

    private var proportionUnit: CGFloat {
        if let ls = pt(.leftShoulder), let rs = pt(.rightShoulder) {
            let sw = hypot(ls.x - rs.x, ls.y - rs.y)
            if sw > 6 {
                return sw
            }
        }
        if let neck = pt(.neck), let root = pt(.root) {
            let torso = hypot(neck.x - root.x, neck.y - root.y)
            if torso > 10 {
                return torso * 0.68
            }
        }
        return min(canvasSize.width, canvasSize.height) * 0.18
    }

    var body: some View {
        let unit = proportionUnit * strokeScale
        let upperArmW = max(unit * 0.21, 3.0)
        let forearmW = max(unit * 0.165, 2.5)
        let thighW = max(unit * 0.26, 3.5)
        let calfW = max(unit * 0.19, 2.8)
        let neckW = max(unit * 0.20, 3.0)
        let contourW = max(unit * 0.045, 1.1)

        ZStack {
            // 1. Soft Filled Silhouette Layer (Head, Neck, Torso, Tapered Rounded Limbs)
            ZStack {
                // Back limbs (legs)
                limbSegment(from: pt(.leftHip), to: pt(.leftKnee), width: thighW)
                limbSegment(from: pt(.leftKnee), to: pt(.leftAnkle), width: calfW)
                limbSegment(from: pt(.rightHip), to: pt(.rightKnee), width: thighW)
                limbSegment(from: pt(.rightKnee), to: pt(.rightAnkle), width: calfW)

                // Organic tapered torso silhouette
                HumanTorsoShape(
                    neck: pt(.neck),
                    leftShoulder: pt(.leftShoulder),
                    rightShoulder: pt(.rightShoulder),
                    leftHip: pt(.leftHip),
                    rightHip: pt(.rightHip),
                    root: pt(.root),
                    shoulderPad: upperArmW * 0.42
                )
                .fill(tint)

                // Neck bridge
                limbSegment(from: pt(.neck), to: inferredHeadBase, width: neckW)

                // Rounded Arms
                limbSegment(from: pt(.leftShoulder), to: pt(.leftElbow), width: upperArmW)
                limbSegment(from: pt(.leftElbow), to: pt(.leftWrist), width: forearmW)
                limbSegment(from: pt(.rightShoulder), to: pt(.rightElbow), width: upperArmW)
                limbSegment(from: pt(.rightElbow), to: pt(.rightWrist), width: forearmW)

                // Simple smooth faceless head oval
                if let head = inferredHeadGeometry(unit: unit) {
                    HumanHeadShape(center: head.center, size: head.size, angle: head.angle)
                        .fill(tint)
                }
            }
            .opacity(0.68)

            // 2. Crisp Subtle Hairline Edge Highlight (keeps silhouette legible on any exposure)
            ZStack {
                HumanTorsoShape(
                    neck: pt(.neck),
                    leftShoulder: pt(.leftShoulder),
                    rightShoulder: pt(.rightShoulder),
                    leftHip: pt(.leftHip),
                    rightHip: pt(.rightHip),
                    root: pt(.root),
                    shoulderPad: upperArmW * 0.42
                )
                .stroke(tint, style: StrokeStyle(lineWidth: contourW, lineCap: .round, lineJoin: .round))

                if let head = inferredHeadGeometry(unit: unit) {
                    HumanHeadShape(center: head.center, size: head.size, angle: head.angle)
                        .stroke(tint, lineWidth: contourW)
                }

                // Subtle skeletal spine/limb flow guides inside silhouette
                skeletalOutlinePath
                    .stroke(tint.opacity(0.55), style: StrokeStyle(lineWidth: max(contourW * 0.9, 1.0), lineCap: .round, lineJoin: .round))
            }
            .opacity(0.95)
        }
    }

    @ViewBuilder
    private func limbSegment(from a: CGPoint?, to b: CGPoint?, width: CGFloat) -> some View {
        if let a, let b {
            LimbCapsuleShape(start: a, end: b, width: width)
                .fill(tint)
        }
    }

    private var skeletalOutlinePath: Path {
        var path = Path()
        let pairs: [(PoseJointName, PoseJointName)] = [
            (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
            (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
            (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
            (.rightHip, .rightKnee), (.rightKnee, .rightAnkle)
        ]
        for (aName, bName) in pairs {
            if let a = pt(aName), let b = pt(bName) {
                path.move(to: a)
                path.addLine(to: b)
            }
        }
        return path
    }

    private var inferredHeadBase: CGPoint? {
        guard let neck = pt(.neck) else { return nil }
        if let head = inferredHeadGeometry(unit: proportionUnit * strokeScale) {
            return CGPoint(
                x: neck.x + (head.center.x - neck.x) * 0.65,
                y: neck.y + (head.center.y - neck.y) * 0.65
            )
        }
        return nil
    }

    private struct HeadGeometry {
        let center: CGPoint
        let size: CGSize
        let angle: Angle
    }

    private func inferredHeadGeometry(unit: CGFloat) -> HeadGeometry? {
        let headJoints = [pt(.nose), pt(.leftEye), pt(.rightEye), pt(.leftEar), pt(.rightEar)].compactMap { $0 }
        let neck = pt(.neck)

        let center: CGPoint
        if !headJoints.isEmpty {
            let avgX = headJoints.map(\.x).reduce(0, +) / CGFloat(headJoints.count)
            let avgY = headJoints.map(\.y).reduce(0, +) / CGFloat(headJoints.count)
            // Lift slightly above facial feature plane so the oval encloses the cranium naturally
            center = CGPoint(x: avgX, y: avgY - unit * 0.06)
        } else if let neck {
            center = CGPoint(x: neck.x, y: neck.y - unit * 0.36)
        } else {
            return nil
        }

        let headWidth = max(unit * 0.44, 7.0)
        let headHeight = max(unit * 0.56, 8.5)

        var angle = Angle.zero
        if let neck {
            let dx = center.x - neck.x
            let dy = center.y - neck.y
            let radians = Double(atan2(dx, -dy))
            // Clamp tilt gently so extreme detections don't flip head oval awkwardly
            let clamped = min(max(radians, -0.55), 0.55)
            angle = .radians(clamped)
        }

        return HeadGeometry(center: center, size: CGSize(width: headWidth, height: headHeight), angle: angle)
    }
}

// MARK: - Custom SwiftUI Shapes for Organic Silhouette Geometry

private struct HumanHeadShape: Shape {
    let center: CGPoint
    let size: CGSize
    let angle: Angle

    func path(in _: CGRect) -> Path {
        let baseRect = CGRect(
            x: -size.width * 0.5,
            y: -size.height * 0.5,
            width: size.width,
            height: size.height
        )
        let ellipse = Path(ellipseIn: baseRect)
        let transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: CGFloat(angle.radians))
        return ellipse.applying(transform)
    }
}

private struct LimbCapsuleShape: Shape {
    let start: CGPoint
    let end: CGPoint
    let width: CGFloat

    func path(in _: CGRect) -> Path {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        let radius = max(width * 0.5, 1.5)

        if length < 0.5 {
            return Path(ellipseIn: CGRect(x: start.x - radius, y: start.y - radius, width: width, height: width))
        }

        let rect = CGRect(x: -radius, y: -radius, width: length + width, height: width)
        let capsule = Path(roundedRect: rect, cornerRadius: radius)
        let angle = atan2(dy, dx)
        let transform = CGAffineTransform(translationX: start.x, y: start.y)
            .rotated(by: angle)
        return capsule.applying(transform)
    }
}

private struct HumanTorsoShape: Shape {
    let neck: CGPoint?
    let leftShoulder: CGPoint?
    let rightShoulder: CGPoint?
    let leftHip: CGPoint?
    let rightHip: CGPoint?
    let root: CGPoint?
    let shoulderPad: CGFloat

    func path(in _: CGRect) -> Path {
        guard let ls = leftShoulder, let rs = rightShoulder else { return Path() }

        let lh: CGPoint
        let rh: CGPoint
        if let leftHip, let rightHip {
            lh = leftHip
            rh = rightHip
        } else if let root {
            let half = hypot(ls.x - rs.x, ls.y - rs.y) * 0.34
            lh = CGPoint(x: root.x + half, y: root.y)
            rh = CGPoint(x: root.x - half, y: root.y)
        } else {
            return Path()
        }

        let topMid = neck ?? CGPoint(x: (ls.x + rs.x) * 0.5, y: (ls.y + rs.y) * 0.5 - shoulderPad * 0.3)
        let botMid = root ?? CGPoint(x: (lh.x + rh.x) * 0.5, y: (lh.y + rh.y) * 0.5 + shoulderPad * 0.25)

        // Soft waist inset for a natural human silhouette
        let centerX = (ls.x + rs.x + lh.x + rh.x) * 0.25
        let waistY = ((ls.y + rs.y) * 0.5) * 0.42 + ((lh.y + rh.y) * 0.5) * 0.58
        let leftWaist = CGPoint(x: ls.x * 0.45 + lh.x * 0.45 + centerX * 0.10, y: waistY)
        let rightWaist = CGPoint(x: rs.x * 0.45 + rh.x * 0.45 + centerX * 0.10, y: waistY)

        var path = Path()
        path.move(to: topMid)
        path.addQuadCurve(
            to: ls,
            control: CGPoint(x: (topMid.x + ls.x) * 0.5, y: min(topMid.y, ls.y) - shoulderPad * 0.18)
        )
        path.addQuadCurve(to: lh, control: leftWaist)
        path.addQuadCurve(
            to: botMid,
            control: CGPoint(x: (lh.x + botMid.x) * 0.5, y: max(lh.y, botMid.y) + shoulderPad * 0.35)
        )
        path.addQuadCurve(
            to: rh,
            control: CGPoint(x: (rh.x + botMid.x) * 0.5, y: max(rh.y, botMid.y) + shoulderPad * 0.35)
        )
        path.addQuadCurve(to: rs, control: rightWaist)
        path.addQuadCurve(
            to: topMid,
            control: CGPoint(x: (topMid.x + rs.x) * 0.5, y: min(topMid.y, rs.y) - shoulderPad * 0.18)
        )
        path.closeSubpath()
        return path
    }
}
