import CoreGraphics
import Foundation

/// Pure value-type snapshot of raw Vision detections mapped into upright normalized viewport space
/// (origin top-left, 0...1 along width and height). Used by `CompositionAnalyzer` and the Settings debug overlay.
struct VisionSceneSnapshot: Equatable {
    var salientBoxes: [CGRect]
    var faceBoxes: [CGRect]
    var humanBoxes: [CGRect]
    /// Horizon roll angle in degrees (positive = counter-clockwise tilt, negative = clockwise tilt).
    var horizonAngleDegrees: Double?
    /// Confidence in [0...1] reported by `VNDetectHorizonRequest`.
    var horizonConfidence: Double
    /// Inference latency in milliseconds (for on-device diagnostics only).
    var analysisDurationMS: Double
    /// Measured effective analysis rate in Hz (for on-device diagnostics only).
    var analysisHz: Double

    static let empty = VisionSceneSnapshot(
        salientBoxes: [],
        faceBoxes: [],
        humanBoxes: [],
        horizonAngleDegrees: nil,
        horizonConfidence: 0,
        analysisDurationMS: 0,
        analysisHz: 0
    )

    var hasAnySubject: Bool {
        !faceBoxes.isEmpty || !humanBoxes.isEmpty || !salientBoxes.isEmpty
    }
}

/// Reason category explaining the primary coaching action.
enum CompositionHintKind: Equatable {
    case searching
    case levelHorizon
    case zoomIn(factor: Double)
    case stepBack
    case moveLeft
    case moveRight
    case tiltUp
    case tiltDown
    case aligned

    /// Short, calm analog hint rendered in the viewfinder pill.
    var displayText: String {
        switch self {
        case .searching:
            return "Scanning frame…"
        case .levelHorizon:
            return "Level the horizon"
        case .zoomIn(let factor):
            return String(format: "Zoom in %.1fx", factor)
        case .stepBack:
            return "Step back"
        case .moveLeft:
            return "Move left"
        case .moveRight:
            return "Move right"
        case .tiltUp:
            return "Tilt up"
        case .tiltDown:
            return "Tilt down"
        case .aligned:
            return "Aligned"
        }
    }
}

/// Output of `CompositionAnalyzer`: proposed normalized crop frame (top-left 0...1), short coaching hint,
/// alignment status for shutter glow/haptic, and raw detections for optional debug display.
struct CompositionSuggestion: Equatable {
    /// Proposed optimal crop rectangle in normalized top-left viewport coordinates (0...1), nil while searching.
    var suggestedCropRect: CGRect?
    /// Short coaching instruction.
    var hint: CompositionHintKind
    /// True when the user's current framing matches the suggestion within tolerances.
    var isAligned: Bool
    /// Normalized alignment score in [0...1].
    var alignmentScore: Double
    /// Horizon tilt in degrees if detected with sufficient confidence.
    var horizonAngleDegrees: Double?
    /// Snapshot of raw Vision detections for the Settings debug overlay.
    var rawSnapshot: VisionSceneSnapshot

    static let idle = CompositionSuggestion(
        suggestedCropRect: nil,
        hint: .searching,
        isAligned: false,
        alignmentScore: 0,
        horizonAngleDegrees: nil,
        rawSnapshot: .empty
    )
}
