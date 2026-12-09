import CoreGraphics
import Foundation

/// Pure, deterministic composition engine (no AVFoundation or Vision runtime dependencies)
/// evaluating rule-of-thirds placement, portrait headroom, subject scale, and horizon level.
struct CompositionAnalyzer {
    struct Configuration: Equatable {
        /// Maximum acceptable horizon roll tilt (degrees) before prompting "Level the horizon".
        var horizonToleranceDegrees: Double = 2.5
        /// Minimum Vision horizon confidence required before enforcing horizon leveling.
        var minHorizonConfidence: Double = 0.35
        /// Horizontal/vertical subject offset tolerance (fraction of frame) for alignment lock.
        var positionTolerance: CGFloat = 0.07
        /// Zoom factor threshold above which we suggest zooming in (e.g. 1.2x+).
        var zoomInThreshold: Double = 1.18
        /// Minimum top margin above a detected face to maintain comfortable headroom.
        var minFaceHeadroom: CGFloat = 0.07
        /// Target top margin above a detected face inside proposed portrait crops.
        var idealFaceHeadroom: CGFloat = 0.13
        /// Maximum comfortable subject height before suggesting stepping back.
        var maxSubjectFillHeight: CGFloat = 0.86

        static let `default` = Configuration()
    }

    let config: Configuration

    init(config: Configuration = .default) {
        self.config = config
    }

    // MARK: - Pure Coordinate Mapping (Sensor Buffer -> Active Viewport Aspect)

    /// Converts a Vision bounding box (bottom-left normalized, upright sensor coordinates)
    /// into top-left normalized viewport coordinates accounting for aspect-fill cropping.
    static func mapVisionRectToViewport(
        _ visionRect: CGRect,
        sensorPortraitRatio: CGFloat,
        viewportRatio: CGFloat
    ) -> CGRect {
        let topLeft = CGRect(
            x: visionRect.minX,
            y: 1.0 - visionRect.maxY,
            width: visionRect.width,
            height: visionRect.height
        )
        return mapSensorRectToViewport(
            topLeft,
            sensorPortraitRatio: sensorPortraitRatio,
            viewportRatio: viewportRatio
        )
    }

    /// Maps an upright top-left normalized sensor rect into an aspect-filled viewport rect,
    /// matching how `AVCaptureVideoPreviewLayer(.resizeAspectFill)` crops the camera sensor.
    static func mapSensorRectToViewport(
        _ sensorTopLeftRect: CGRect,
        sensorPortraitRatio: CGFloat,
        viewportRatio: CGFloat
    ) -> CGRect {
        guard sensorPortraitRatio > 0.01, viewportRatio > 0.01 else {
            return clampUnitRect(sensorTopLeftRect)
        }

        let visibleX: CGFloat
        let visibleY: CGFloat
        let visibleW: CGFloat
        let visibleH: CGFloat

        if sensorPortraitRatio > viewportRatio {
            // Sensor is wider than viewport (e.g. 3:4 sensor in 9:16 viewport) -> crop left/right
            visibleW = viewportRatio / sensorPortraitRatio
            visibleX = (1.0 - visibleW) * 0.5
            visibleY = 0
            visibleH = 1.0
        } else {
            // Sensor is taller than viewport (e.g. 3:4 sensor in 4:5 or 1:1 viewport) -> crop top/bottom
            visibleW = 1.0
            visibleX = 0
            visibleH = sensorPortraitRatio / viewportRatio
            visibleY = (1.0 - visibleH) * 0.5
        }

        let mapped = CGRect(
            x: (sensorTopLeftRect.minX - visibleX) / max(visibleW, 0.001),
            y: (sensorTopLeftRect.minY - visibleY) / max(visibleH, 0.001),
            width: sensorTopLeftRect.width / max(visibleW, 0.001),
            height: sensorTopLeftRect.height / max(visibleH, 0.001)
        )
        return clampUnitRect(mapped)
    }

    // MARK: - Core Pure Composition Analysis

    func analyze(
        snapshot: VisionSceneSnapshot,
        aspectRatio: AspectRatioOption
    ) -> CompositionSuggestion {
        let validHorizon: Double? = {
            guard let deg = snapshot.horizonAngleDegrees,
                  snapshot.horizonConfidence >= config.minHorizonConfidence else {
                return nil
            }
            return deg
        }()

        let primaryFace = largestBox(in: snapshot.faceBoxes)
        let primaryHuman = largestBox(in: snapshot.humanBoxes)
        let primarySalient = largestBox(in: snapshot.salientBoxes)

        guard let subject = buildPrimarySubject(
            face: primaryFace,
            human: primaryHuman,
            salient: primarySalient
        ) else {
            if let deg = validHorizon, abs(deg) >= config.horizonToleranceDegrees {
                return CompositionSuggestion(
                    suggestedCropRect: CGRect(x: 0.06, y: 0.06, width: 0.88, height: 0.88),
                    hint: .levelHorizon,
                    isAligned: false,
                    alignmentScore: max(0, 1.0 - abs(deg) / 15.0),
                    horizonAngleDegrees: deg,
                    rawSnapshot: snapshot
                )
            }
            return CompositionSuggestion(
                suggestedCropRect: nil,
                hint: .searching,
                isAligned: false,
                alignmentScore: 0,
                horizonAngleDegrees: validHorizon,
                rawSnapshot: snapshot
            )
        }

        // 1. Target rule-of-thirds / portrait eye-line anchor in the current frame
        let targetAnchor = preferredTargetAnchor(for: subject)

        // Signed shift required for the subject to reach the ideal target inside the viewfinder:
        //   deltaX > 0 -> subject must move RIGHT in viewfinder -> photographer moves camera LEFT ("Move left")
        //   deltaY > 0 -> subject must move DOWN in viewfinder  -> photographer tilts camera UP ("Tilt up")
        let deltaSubjectX = targetAnchor.x - subject.focusAnchor.x
        let deltaSubjectY = targetAnchor.y - subject.focusAnchor.y

        // 2. Scale / headroom / horizon checks
        let desiredZoom = computeDesiredZoomFactor(for: subject)
        let horizonError = validHorizon.map { abs($0) } ?? 0.0
        let horizonNeedsFix = horizonError >= config.horizonToleranceDegrees
        let faceHeadroomClipped = (primaryFace != nil && primaryFace!.minY < config.minFaceHeadroom)
        let subjectTooClose = subject.bounds.height > config.maxSubjectFillHeight || subject.bounds.width > 0.90

        // 3. Alignment score in [0...1]
        let posPenalty = Double(hypot(deltaSubjectX, deltaSubjectY)) * 2.2
        let zoomPenalty = max(0.0, desiredZoom - 1.0) * 0.75
        let horizonPenalty = horizonNeedsFix ? min(0.45, horizonError / 12.0) : 0.0
        let tightPenalty = (subjectTooClose || faceHeadroomClipped) ? 0.25 : 0.0
        let score = min(max(1.0 - posPenalty - zoomPenalty - horizonPenalty - tightPenalty, 0.0), 1.0)

        // 4. Prioritize clearest calm coaching hint
        let hint: CompositionHintKind
        let aligned: Bool

        if horizonNeedsFix {
            hint = .levelHorizon
            aligned = false
        } else if subjectTooClose {
            hint = .stepBack
            aligned = false
        } else if faceHeadroomClipped {
            hint = .tiltUp
            aligned = false
        } else if desiredZoom >= config.zoomInThreshold {
            let roundedZoom = (desiredZoom * 10.0).rounded() / 10.0
            hint = .zoomIn(factor: max(1.2, min(roundedZoom, 2.5)))
            aligned = false
        } else if abs(deltaSubjectX) >= config.positionTolerance || abs(deltaSubjectY) >= config.positionTolerance {
            if abs(deltaSubjectX) >= abs(deltaSubjectY) {
                hint = deltaSubjectX > 0 ? .moveLeft : .moveRight
            } else {
                hint = deltaSubjectY > 0 ? .tiltUp : .tiltDown
            }
            aligned = false
        } else {
            hint = .aligned
            aligned = true
        }

        // 5. Build visual amber suggestion rectangle reflecting the proposed crop
        let suggestedCrop: CGRect
        if aligned {
            suggestedCrop = CGRect(x: 0.04, y: 0.04, width: 0.92, height: 0.92)
        } else {
            let visualScale: CGFloat = desiredZoom >= config.zoomInThreshold
                ? CGFloat(1.0 / desiredZoom)
                : 0.80
            suggestedCrop = buildSuggestedCrop(
                for: subject,
                targetAnchor: targetAnchor,
                cropScale: visualScale
            )
        }

        return CompositionSuggestion(
            suggestedCropRect: suggestedCrop,
            hint: hint,
            isAligned: aligned,
            alignmentScore: aligned ? max(score, 0.90) : score,
            horizonAngleDegrees: validHorizon,
            rawSnapshot: snapshot
        )
    }

    // MARK: - Internal Composition Heuristics

    private struct PrimarySubject {
        let bounds: CGRect
        let focusAnchor: CGPoint
        let isPortrait: Bool
        let faceBox: CGRect?
    }

    private func buildPrimarySubject(
        face: CGRect?,
        human: CGRect?,
        salient: CGRect?
    ) -> PrimarySubject? {
        if let face {
            let portraitBounds: CGRect
            if let human, human.intersects(face) {
                portraitBounds = human.union(face)
            } else {
                portraitBounds = Self.clampUnitRect(CGRect(
                    x: face.minX - face.width * 0.65,
                    y: max(0, face.minY - face.height * 0.25),
                    width: face.width * 2.3,
                    height: face.height * 2.6
                ))
            }
            // Eye-line sits ~38% down from top of face box
            let eyes = CGPoint(x: face.midX, y: face.minY + face.height * 0.38)
            return PrimarySubject(bounds: portraitBounds, focusAnchor: eyes, isPortrait: true, faceBox: face)
        }

        if let human {
            let upperCenter = CGPoint(x: human.midX, y: human.minY + human.height * 0.28)
            return PrimarySubject(bounds: human, focusAnchor: upperCenter, isPortrait: true, faceBox: nil)
        }

        if let salient {
            return PrimarySubject(
                bounds: salient,
                focusAnchor: CGPoint(x: salient.midX, y: salient.midY),
                isPortrait: false,
                faceBox: nil
            )
        }

        return nil
    }

    private func preferredTargetAnchor(for subject: PrimarySubject) -> CGPoint {
        let horizontalTargets: [CGFloat] = [1.0 / 3.0, 0.50, 2.0 / 3.0]
        let targetX = horizontalTargets.min { a, b in
            abs(subject.focusAnchor.x - a) < abs(subject.focusAnchor.x - b)
        } ?? 0.50

        let targetY: CGFloat
        if subject.isPortrait {
            targetY = 1.0 / 3.0
        } else {
            let verticalTargets: [CGFloat] = [1.0 / 3.0, 0.50, 2.0 / 3.0]
            targetY = verticalTargets.min { a, b in
                abs(subject.focusAnchor.y - a) < abs(subject.focusAnchor.y - b)
            } ?? 0.50
        }
        return CGPoint(x: targetX, y: targetY)
    }

    private func computeDesiredZoomFactor(for subject: PrimarySubject) -> Double {
        if let face = subject.faceBox {
            if face.height < 0.14 {
                let rawZoom = Double(0.19 / max(face.height, 0.06))
                return min(max(rawZoom, 1.0), 2.5)
            }
            return 1.0
        }

        let maxDim = max(subject.bounds.width, subject.bounds.height)
        if maxDim < 0.35 {
            let rawZoom = Double(0.46 / max(maxDim, 0.16))
            return min(max(rawZoom, 1.0), 2.5)
        }
        return 1.0
    }

    private func buildSuggestedCrop(
        for subject: PrimarySubject,
        targetAnchor: CGPoint,
        cropScale: CGFloat
    ) -> CGRect {
        let w = min(max(cropScale, 0.42), 0.90)
        let h = w

        var originX = subject.focusAnchor.x - targetAnchor.x * w
        var originY = subject.focusAnchor.y - targetAnchor.y * h

        if let face = subject.faceBox {
            let maxOriginYForHeadroom = face.minY - config.idealFaceHeadroom * h
            if originY > maxOriginYForHeadroom {
                originY = maxOriginYForHeadroom
            }
        }

        originX = min(max(originX, 0.02), 0.98 - w)
        originY = min(max(originY, 0.02), 0.98 - h)
        return CGRect(x: originX, y: originY, width: w, height: h)
    }

    private func largestBox(in boxes: [CGRect]) -> CGRect? {
        boxes.max { ($0.width * $0.height) < ($1.width * $1.height) }
    }

    private static func clampUnitRect(_ r: CGRect) -> CGRect {
        let minX = min(max(r.minX, 0.0), 1.0)
        let minY = min(max(r.minY, 0.0), 1.0)
        let maxX = min(max(r.maxX, minX), 1.0)
        let maxY = min(max(r.maxY, minY), 1.0)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// Lightweight temporal smoother preventing flickering hints and jittery rectangles on live video.
final class CompositionSmoother {
    private let alpha: CGFloat
    private let requiredStableFramesForAlignment: Int

    private var smoothedCrop: CGRect?
    private var consecutiveAlignedFrames: Int = 0
    private var lastHint: CompositionHintKind = .searching
    private var candidateHint: CompositionHintKind?
    private var candidateHintCount: Int = 0

    init(alpha: CGFloat = 0.28, requiredStableFramesForAlignment: Int = 2) {
        self.alpha = alpha
        self.requiredStableFramesForAlignment = requiredStableFramesForAlignment
    }

    func reset() {
        smoothedCrop = nil
        consecutiveAlignedFrames = 0
        lastHint = .searching
        candidateHint = nil
        candidateHintCount = 0
    }

    func smooth(_ next: CompositionSuggestion) -> CompositionSuggestion {
        var result = next

        if let nextCrop = next.suggestedCropRect {
            if let current = smoothedCrop {
                let blended = CGRect(
                    x: current.origin.x + (nextCrop.origin.x - current.origin.x) * alpha,
                    y: current.origin.y + (nextCrop.origin.y - current.origin.y) * alpha,
                    width: current.width + (nextCrop.width - current.width) * alpha,
                    height: current.height + (nextCrop.height - current.height) * alpha
                )
                smoothedCrop = blended
                result.suggestedCropRect = blended
            } else {
                smoothedCrop = nextCrop
            }
        } else {
            smoothedCrop = nil
        }

        if next.isAligned {
            consecutiveAlignedFrames += 1
            result.isAligned = consecutiveAlignedFrames >= requiredStableFramesForAlignment
        } else {
            consecutiveAlignedFrames = 0
            result.isAligned = false
        }

        if lastHint == .searching && next.hint != .searching {
            lastHint = next.hint
            candidateHint = nil
            candidateHintCount = 0
        } else if next.hint == lastHint {
            candidateHint = nil
            candidateHintCount = 0
        } else if next.hint == candidateHint {
            candidateHintCount += 1
            if candidateHintCount >= 2 || next.hint == .aligned {
                lastHint = next.hint
                candidateHint = nil
                candidateHintCount = 0
            }
        } else {
            candidateHint = next.hint
            candidateHintCount = 1
        }
        result.hint = result.isAligned ? .aligned : lastHint

        return result
    }
}
