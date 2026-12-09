import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import UIKit
import Vision

/// Result of extracting human body pose(s) from a user-selected photo for "Copy a Pose".
struct ExtractedPhotoPose {
    let primaryJoints: [PoseJointName: PosePoint]
    let additionalFigures: [[PoseJointName: PosePoint]]

    var suggestedCategory: PoseCategory {
        additionalFigures.isEmpty ? .her : .couples
    }
}

enum PoseExtractionError: Error, LocalizedError {
    case unreadableImage
    case noPersonFound
    case visionFailed(Error)

    var errorDescription: String? {
        switch self {
        case .unreadableImage:
            return "Could not read this photo. Please try a different image from your library."
        case .noPersonFound:
            return "No person was found in this photo. Choose a clearer shot where the subject's body is visible."
        case .visionFailed:
            return "Could not analyze this photo right now. Please try another image."
        }
    }
}

/// Throttled (~4 Hz) background Vision service running `VNDetectHumanBodyPoseRequest` for live
/// pose matching on the camera preview, plus static photo extraction for "Copy a Pose".
final class PoseVisionService {
    private let minAnalysisInterval: CFAbsoluteTime = 0.25
    private let visionQueue = DispatchQueue(label: "com.framework.vision.poseguide", qos: .userInitiated)

    private let matcher: PoseMatcher
    private let stateLock = NSLock()
    private var activePose: Pose?
    private var isBusy: Bool = false
    private var lastAnalysisStart: CFAbsoluteTime = 0
    private var consecutiveMatchedFrames: Int = 0
    private var consecutiveUnmatchedFrames: Int = 0
    private var stableMatchedState: Bool = false

    var onMatchUpdated: ((PoseMatchResult) -> Void)?

    init(matcher: PoseMatcher = PoseMatcher()) {
        self.matcher = matcher
    }

    // MARK: - Active Target Pose Control

    func setTargetPose(_ pose: Pose?) {
        stateLock.lock()
        activePose = pose
        consecutiveMatchedFrames = 0
        consecutiveUnmatchedFrames = 0
        stableMatchedState = false
        stateLock.unlock()

        let required = pose?.allFigures.count ?? 1
        DispatchQueue.main.async { [weak self] in
            self?.onMatchUpdated?(.idle(requiredFigures: required))
        }
    }

    // MARK: - Live Preview Frame Matching (Called on AVCaptureVideoDataOutput queue)

    func processFrame(
        _ pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation
    ) {
        let now = CFAbsoluteTimeGetCurrent()

        stateLock.lock()
        guard let target = activePose, !isBusy, (now - lastAnalysisStart) >= minAnalysisInterval else {
            stateLock.unlock()
            return
        }
        isBusy = true
        lastAnalysisStart = now
        stateLock.unlock()

        visionQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.lock()
                self.isBusy = false
                self.stateLock.unlock()
            }

            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: orientation,
                options: [:]
            )
            let detected = Self.detectPeople(using: handler)
            let rawResult = self.matcher.match(detectedPeople: detected, targetPose: target)

            // Apply gentle 2-frame debounce so amber match glow and haptics stay calm
            self.stateLock.lock()
            let stillActive = (self.activePose?.id == target.id)
            if rawResult.isMatched {
                self.consecutiveMatchedFrames += 1
                self.consecutiveUnmatchedFrames = 0
                if self.consecutiveMatchedFrames >= 2 {
                    self.stableMatchedState = true
                }
            } else {
                self.consecutiveUnmatchedFrames += 1
                self.consecutiveMatchedFrames = 0
                if self.consecutiveUnmatchedFrames >= 2 {
                    self.stableMatchedState = false
                }
            }
            let smoothedMatched = self.stableMatchedState
            self.stateLock.unlock()

            guard stillActive else { return }

            let finalResult = PoseMatchResult(
                averageDistance: rawResult.averageDistance,
                isMatched: smoothedMatched,
                matchedJointCount: rawResult.matchedJointCount,
                matchedFigureCount: rawResult.matchedFigureCount,
                requiredFigureCount: rawResult.requiredFigureCount,
                score: rawResult.score,
                statusHint: smoothedMatched ? "Pose matched" : rawResult.statusHint
            )

            DispatchQueue.main.async {
                self.onMatchUpdated?(finalResult)
            }
        }
    }

    // MARK: - Static Photo Pose Extraction ("Copy a Pose")

    func extractPose(from imageData: Data) async -> Result<ExtractedPhotoPose, PoseExtractionError> {
        await withCheckedContinuation { continuation in
            visionQueue.async {
                guard let uiImage = UIImage(data: imageData),
                      let cgImage = uiImage.cgImage else {
                    continuation.resume(returning: .failure(.unreadableImage))
                    return
                }

                let orientation = Self.cgImagePropertyOrientation(from: uiImage.imageOrientation)
                let request = VNDetectHumanBodyPoseRequest()
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])

                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: .failure(.visionFailed(error)))
                    return
                }

                let observations = request.results ?? []
                let minConfidence: Float = 0.25

                // Extract people with at least 5 confident joints, sorted by completeness
                let extractedFigures: [[PoseJointName: PosePoint]] = observations
                    .compactMap { obs -> [PoseJointName: PosePoint]? in
                        let joints = Self.extractJointMap(from: obs, minConfidence: minConfidence)
                        return joints.count >= 5 ? joints : nil
                    }
                    .sorted { $0.count > $1.count }

                guard let primary = extractedFigures.first else {
                    continuation.resume(returning: .failure(.noPersonFound))
                    return
                }

                let extras = Array(extractedFigures.dropFirst().prefix(1))
                continuation.resume(returning: .success(
                    ExtractedPhotoPose(primaryJoints: primary, additionalFigures: extras)
                ))
            }
        }
    }

    // MARK: - Vision Joint Mapping (All 19 VNHumanBodyPoseObservation Joints)

    private static let jointMapping: [(PoseJointName, VNHumanBodyPoseObservation.JointName)] = [
        (.nose, .nose),
        (.leftEye, .leftEye),
        (.rightEye, .rightEye),
        (.leftEar, .leftEar),
        (.rightEar, .rightEar),
        (.neck, .neck),
        (.leftShoulder, .leftShoulder),
        (.rightShoulder, .rightShoulder),
        (.leftElbow, .leftElbow),
        (.rightElbow, .rightElbow),
        (.leftWrist, .leftWrist),
        (.rightWrist, .rightWrist),
        (.root, .root),
        (.leftHip, .leftHip),
        (.rightHip, .rightHip),
        (.leftKnee, .leftKnee),
        (.rightKnee, .rightKnee),
        (.leftAnkle, .leftAnkle),
        (.rightAnkle, .rightAnkle)
    ]

    private static func detectPeople(using handler: VNImageRequestHandler) -> [DetectedPersonPose] {
        let request = VNDetectHumanBodyPoseRequest()
        do {
            try handler.perform([request])
        } catch {
            return []
        }

        guard let observations = request.results, !observations.isEmpty else {
            return []
        }

        return observations.compactMap { observation in
            guard let recognized = try? observation.recognizedPoints(.all) else { return nil }
            var map: [PoseJointName: DetectedPoseJoint] = [:]
            map.reserveCapacity(19)

            for (poseKey, vnKey) in jointMapping {
                guard let pt = recognized[vnKey], pt.confidence > 0.05 else { continue }
                // Convert Vision bottom-left (0...1) to top-left (0...1)
                let topLeftPoint = PosePoint(
                    x: min(max(Double(pt.location.x), 0.0), 1.0),
                    y: min(max(1.0 - Double(pt.location.y), 0.0), 1.0)
                )
                map[poseKey] = DetectedPoseJoint(point: topLeftPoint, confidence: pt.confidence)
            }

            return map.isEmpty ? nil : DetectedPersonPose(joints: map)
        }
    }

    private static func extractJointMap(
        from observation: VNHumanBodyPoseObservation,
        minConfidence: Float
    ) -> [PoseJointName: PosePoint] {
        guard let recognized = try? observation.recognizedPoints(.all) else { return [:] }
        var map: [PoseJointName: PosePoint] = [:]
        map.reserveCapacity(19)

        for (poseKey, vnKey) in jointMapping {
            guard let pt = recognized[vnKey], pt.confidence >= minConfidence else { continue }
            map[poseKey] = PosePoint(
                x: min(max(Double(pt.location.x), 0.0), 1.0),
                y: min(max(1.0 - Double(pt.location.y), 0.0), 1.0)
            )
        }
        return map
    }

    private static func cgImagePropertyOrientation(
        from orientation: UIImage.Orientation
    ) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
