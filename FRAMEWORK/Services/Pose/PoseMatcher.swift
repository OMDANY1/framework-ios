import Foundation

/// Single joint detected by Vision (normalized top-left 0...1 coordinates + confidence 0...1).
struct DetectedPoseJoint: Equatable, Hashable {
    let point: PosePoint
    let confidence: Float
}

/// Complete or partial skeleton for one detected person.
struct DetectedPersonPose: Equatable, Hashable {
    let joints: [PoseJointName: DetectedPoseJoint]

    var confidentJointCount: Int {
        joints.values.filter { $0.confidence >= 0.30 }.count
    }
}

/// Deterministic output of comparing live Vision body-pose detections against a target `Pose`.
struct PoseMatchResult: Equatable {
    let averageDistance: Double
    let isMatched: Bool
    let matchedJointCount: Int
    let matchedFigureCount: Int
    let requiredFigureCount: Int
    /// Smooth 0...1 alignment score (1.0 = exact match).
    let score: Double
    /// Optional concise live coaching feedback (e.g., when a second person is needed).
    let statusHint: String?

    static func idle(requiredFigures: Int = 1) -> PoseMatchResult {
        PoseMatchResult(
            averageDistance: .infinity,
            isMatched: false,
            matchedJointCount: 0,
            matchedFigureCount: 0,
            requiredFigureCount: max(requiredFigures, 1),
            score: 0.0,
            statusHint: nil
        )
    }
}

/// Pure, unit-testable pose similarity evaluator using translation- and scale-invariant
/// Procrustes-style centroid/RMS normalization across overlapping Vision joints.
/// Supports both single-person (Her / Him) and multi-person (Couples / Friends) matching.
struct PoseMatcher {
    /// Maximum normalized mean joint distance considered a match.
    let tolerance: Double
    /// Minimum Vision joint confidence to include a joint in comparison.
    let minJointConfidence: Float
    /// Minimum overlapping core joints required per figure to score a match.
    let minJointsPerFigure: Int

    init(
        tolerance: Double = 0.28,
        minJointConfidence: Float = 0.30,
        minJointsPerFigure: Int = 5
    ) {
        self.tolerance = tolerance
        self.minJointConfidence = minJointConfidence
        self.minJointsPerFigure = minJointsPerFigure
    }

    struct SingleFigureEvaluation: Equatable {
        let averageDistance: Double
        let matchedJointCount: Int
    }

    // MARK: - Public Matching Entry Point

    func match(
        detectedPeople: [DetectedPersonPose],
        targetPose: Pose
    ) -> PoseMatchResult {
        let targets = targetPose.allFigures
        let required = max(targets.count, 1)

        guard !detectedPeople.isEmpty else {
            return PoseMatchResult(
                averageDistance: .infinity,
                isMatched: false,
                matchedJointCount: 0,
                matchedFigureCount: 0,
                requiredFigureCount: required,
                score: 0.0,
                statusHint: required > 1 ? "Frame \(required) people to match" : nil
            )
        }

        // Single-person pose: select the best-matching detected person in frame
        if targets.count == 1 {
            let target = targets[0]
            var best: SingleFigureEvaluation?
            for person in detectedPeople {
                guard let eval = evaluateSingleFigure(detected: person, target: target) else { continue }
                if best == nil || eval.averageDistance < best!.averageDistance {
                    best = eval
                }
            }

            guard let winner = best else {
                return PoseMatchResult(
                    averageDistance: .infinity,
                    isMatched: false,
                    matchedJointCount: 0,
                    matchedFigureCount: 0,
                    requiredFigureCount: 1,
                    score: 0.0,
                    statusHint: nil
                )
            }

            let matched = winner.averageDistance <= tolerance
            return PoseMatchResult(
                averageDistance: winner.averageDistance,
                isMatched: matched,
                matchedJointCount: winner.matchedJointCount,
                matchedFigureCount: 1,
                requiredFigureCount: 1,
                score: alignmentScore(for: winner.averageDistance),
                statusHint: matched ? "Pose matched" : nil
            )
        }

        // Multi-person pose (Couples / Friends):
        // Keep up to 4 most-complete detected people so combinatorial matching stays tiny (<= 12 checks for 2 targets).
        let candidates = Array(
            detectedPeople
                .sorted { $0.confidentJointCount > $1.confidentJointCount }
                .prefix(4)
        )

        if candidates.count < required {
            return PoseMatchResult(
                averageDistance: .infinity,
                isMatched: false,
                matchedJointCount: candidates.map(\.confidentJointCount).reduce(0, +),
                matchedFigureCount: candidates.count,
                requiredFigureCount: required,
                score: 0.0,
                statusHint: "Need \(required) people in frame"
            )
        }

        // Precompute pairwise evaluation matrix [candidateIndex][targetIndex]
        var matrix: [[SingleFigureEvaluation?]] = Array(
            repeating: Array(repeating: nil, count: required),
            count: candidates.count
        )
        for c in 0..<candidates.count {
            for t in 0..<required {
                matrix[c][t] = evaluateSingleFigure(detected: candidates[c], target: targets[t])
            }
        }

        var bestMeanDistance = Double.infinity
        var bestJointSum = 0
        var usedCandidates = Array(repeating: false, count: candidates.count)

        func search(targetIndex: Int, distanceSum: Double, jointSum: Int) {
            if targetIndex == required {
                let mean = distanceSum / Double(required)
                if mean < bestMeanDistance {
                    bestMeanDistance = mean
                    bestJointSum = jointSum
                }
                return
            }
            for c in 0..<candidates.count where !usedCandidates[c] {
                guard let eval = matrix[c][targetIndex] else { continue }
                usedCandidates[c] = true
                search(
                    targetIndex: targetIndex + 1,
                    distanceSum: distanceSum + eval.averageDistance,
                    jointSum: jointSum + eval.matchedJointCount
                )
                usedCandidates[c] = false
            }
        }

        search(targetIndex: 0, distanceSum: 0.0, jointSum: 0)

        guard bestMeanDistance.isFinite else {
            return PoseMatchResult(
                averageDistance: .infinity,
                isMatched: false,
                matchedJointCount: 0,
                matchedFigureCount: candidates.count,
                requiredFigureCount: required,
                score: 0.0,
                statusHint: "Step back so both figures are visible"
            )
        }

        let matched = bestMeanDistance <= tolerance
        return PoseMatchResult(
            averageDistance: bestMeanDistance,
            isMatched: matched,
            matchedJointCount: bestJointSum,
            matchedFigureCount: required,
            requiredFigureCount: required,
            score: alignmentScore(for: bestMeanDistance),
            statusHint: matched ? "Pose matched" : nil
        )
    }

    // MARK: - Single-Figure Position- & Scale-Normalized Distance

    func evaluateSingleFigure(
        detected: DetectedPersonPose,
        target: [PoseJointName: PosePoint]
    ) -> SingleFigureEvaluation? {
        var detPoints: [PosePoint] = []
        var tgtPoints: [PosePoint] = []
        detPoints.reserveCapacity(PoseJointName.coreMatchingJoints.count)
        tgtPoints.reserveCapacity(PoseJointName.coreMatchingJoints.count)

        for joint in PoseJointName.coreMatchingJoints {
            guard let tPoint = target[joint],
                  let dJoint = detected.joints[joint],
                  dJoint.confidence >= minJointConfidence,
                  tPoint.isWithinUnitBounds,
                  dJoint.point.isWithinUnitBounds else {
                continue
            }
            detPoints.append(dJoint.point)
            tgtPoints.append(tPoint)
        }

        let requiredJoints = min(minJointsPerFigure, max(4, target.count))
        guard detPoints.count >= requiredJoints else {
            return nil
        }

        guard let normDet = normalizePoints(detPoints),
              let normTgt = normalizePoints(tgtPoints) else {
            return nil
        }

        var sumDist = 0.0
        for i in 0..<normDet.count {
            let dx = normDet[i].x - normTgt[i].x
            let dy = normDet[i].y - normTgt[i].y
            sumDist += hypot(dx, dy)
        }

        let avgDist = sumDist / Double(normDet.count)
        return SingleFigureEvaluation(
            averageDistance: avgDist,
            matchedJointCount: normDet.count
        )
    }

    /// Translates points to zero-mean centroid and scales by RMS radius so matching is
    /// strictly invariant to subject position and distance from the camera.
    func normalizePoints(_ points: [PosePoint]) -> [PosePoint]? {
        guard !points.isEmpty else { return nil }
        let count = Double(points.count)
        let cx = points.reduce(0.0) { $0 + $1.x } / count
        let cy = points.reduce(0.0) { $0 + $1.y } / count

        var sqSum = 0.0
        for p in points {
            let dx = p.x - cx
            let dy = p.y - cy
            sqSum += dx * dx + dy * dy
        }

        let rmsScale = sqrt(sqSum / count)
        guard rmsScale > 1e-4 else { return nil }

        return points.map { p in
            PosePoint(
                x: (p.x - cx) / rmsScale,
                y: (p.y - cy) / rmsScale
            )
        }
    }

    private func alignmentScore(for distance: Double) -> Double {
        guard distance.isFinite else { return 0.0 }
        // Maps distance 0 -> 1.0, distance == tolerance -> ~0.72, distance >= tolerance * 3.5 -> 0.0
        let ceiling = max(tolerance * 3.5, 0.5)
        let raw = 1.0 - (distance / ceiling)
        return min(max(raw, 0.0), 1.0)
    }
}
