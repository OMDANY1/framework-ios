import CoreGraphics
import XCTest
@testable import FRAMEWORK

final class CompositionAnalyzerTests: XCTestCase {
    private let analyzer = CompositionAnalyzer()

    func testEmptySceneReturnsSearchingAndUnaligned() {
        let suggestion = analyzer.analyze(snapshot: .empty, aspectRatio: .threeFour)
        XCTAssertEqual(suggestion.hint, .searching)
        XCTAssertFalse(suggestion.isAligned)
        XCTAssertNil(suggestion.suggestedCropRect)
    }

    func testTiltedHorizonWithHighConfidencePromptsLevelTheHorizon() {
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [CGRect(x: 0.30, y: 0.30, width: 0.40, height: 0.40)],
            faceBoxes: [],
            humanBoxes: [],
            horizonAngleDegrees: 4.2,
            horizonConfidence: 0.82,
            analysisDurationMS: 14,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        XCTAssertEqual(suggestion.hint, .levelHorizon)
        XCTAssertEqual(suggestion.hint.displayText, "Level the horizon")
        XCTAssertFalse(suggestion.isAligned)
        XCTAssertEqual(suggestion.horizonAngleDegrees ?? 0, 4.2, accuracy: 0.001)
    }

    func testLowConfidenceHorizonIsIgnored() {
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [CGRect(x: 0.30, y: 0.30, width: 0.40, height: 0.40)],
            faceBoxes: [],
            humanBoxes: [],
            horizonAngleDegrees: 8.5,
            horizonConfidence: 0.12, // below minHorizonConfidence (0.35)
            analysisDurationMS: 14,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        XCTAssertNotEqual(suggestion.hint, .levelHorizon)
        XCTAssertTrue(suggestion.isAligned)
        XCTAssertNil(suggestion.horizonAngleDegrees)
    }

    func testSubjectTooFarLeftSuggestsMoveLeft() {
        // Subject center at x = 0.16; nearest rule-of-thirds target is 0.333 -> subject must shift right -> move camera left
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [CGRect(x: 0.04, y: 0.28, width: 0.24, height: 0.44)],
            faceBoxes: [],
            humanBoxes: [],
            horizonAngleDegrees: 0.4,
            horizonConfidence: 0.9,
            analysisDurationMS: 12,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        XCTAssertEqual(suggestion.hint, .moveLeft)
        XCTAssertEqual(suggestion.hint.displayText, "Move left")
        XCTAssertFalse(suggestion.isAligned)
        XCTAssertNotNil(suggestion.suggestedCropRect)
    }

    func testSubjectTooFarRightSuggestsMoveRight() {
        // Subject center at x = 0.85; nearest rule-of-thirds target is 0.667 -> move camera right
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [CGRect(x: 0.73, y: 0.28, width: 0.24, height: 0.44)],
            faceBoxes: [],
            humanBoxes: [],
            horizonAngleDegrees: -0.5,
            horizonConfidence: 0.9,
            analysisDurationMS: 12,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        XCTAssertEqual(suggestion.hint, .moveRight)
        XCTAssertEqual(suggestion.hint.displayText, "Move right")
        XCTAssertFalse(suggestion.isAligned)
    }

    func testSmallDistantSubjectSuggestsZoomInWithFactor() {
        // Subject height 0.30 (< 0.35 threshold) -> desired zoom ≈ 0.46 / 0.30 ≈ 1.5x
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [CGRect(x: 0.37, y: 0.35, width: 0.26, height: 0.30)],
            faceBoxes: [],
            humanBoxes: [],
            horizonAngleDegrees: 0.2,
            horizonConfidence: 0.8,
            analysisDurationMS: 15,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        if case .zoomIn(let factor) = suggestion.hint {
            XCTAssertGreaterThanOrEqual(factor, 1.2)
            XCTAssertLessThanOrEqual(factor, 2.5)
            XCTAssertTrue(suggestion.hint.displayText.hasPrefix("Zoom in "))
        } else {
            XCTFail("Expected zoomIn hint, got \(suggestion.hint)")
        }
        XCTAssertFalse(suggestion.isAligned)
        if let crop = suggestion.suggestedCropRect {
            XCTAssertLessThan(crop.width, 0.85)
        } else {
            XCTFail("Expected non-nil tighter suggested crop rect")
        }
    }

    func testFaceWithClippedHeadroomSuggestsTiltUp() {
        // Face top edge at minY = 0.02 (< minFaceHeadroom 0.07)
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [],
            faceBoxes: [CGRect(x: 0.41, y: 0.02, width: 0.18, height: 0.20)],
            humanBoxes: [CGRect(x: 0.26, y: 0.02, width: 0.48, height: 0.62)],
            horizonAngleDegrees: 0.0,
            horizonConfidence: 0.8,
            analysisDurationMS: 16,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        XCTAssertEqual(suggestion.hint, .tiltUp)
        XCTAssertFalse(suggestion.isAligned)
    }

    func testWellComposedPortraitLocksAlignment() {
        // Face centered at x = 0.50, minY = 0.24 (good headroom), eye-line y = 0.24 + 0.20*0.38 = 0.316 (near upper 1/3)
        let snapshot = VisionSceneSnapshot(
            salientBoxes: [CGRect(x: 0.25, y: 0.20, width: 0.50, height: 0.65)],
            faceBoxes: [CGRect(x: 0.41, y: 0.24, width: 0.18, height: 0.20)],
            humanBoxes: [CGRect(x: 0.28, y: 0.22, width: 0.44, height: 0.62)],
            horizonAngleDegrees: 0.8,
            horizonConfidence: 0.85,
            analysisDurationMS: 15,
            analysisHz: 4.0
        )

        let suggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: .threeFour)
        XCTAssertTrue(suggestion.isAligned)
        XCTAssertEqual(suggestion.hint, .aligned)
        XCTAssertEqual(suggestion.hint.displayText, "Aligned")
        XCTAssertGreaterThanOrEqual(suggestion.alignmentScore, 0.90)
    }

    func testMapVisionRectToViewportAcrossAspectRatios() {
        // Centered Vision box (bottom-left origin: minX=0.25, minY=0.25, w=0.50, h=0.50)
        let visionBox = CGRect(x: 0.25, y: 0.25, width: 0.50, height: 0.50)

        // 3:4 sensor -> 3:4 viewport should remain identical
        let mapped34 = CompositionAnalyzer.mapVisionRectToViewport(
            visionBox,
            sensorPortraitRatio: 0.75,
            viewportRatio: 0.75
        )
        XCTAssertEqual(mapped34.minX, 0.25, accuracy: 0.001)
        XCTAssertEqual(mapped34.minY, 0.25, accuracy: 0.001)
        XCTAssertEqual(mapped34.width, 0.50, accuracy: 0.001)
        XCTAssertEqual(mapped34.height, 0.50, accuracy: 0.001)

        // 3:4 sensor -> 1:1 viewport crops top/bottom -> height expands by 1.0 / 0.75 = 1.333x while center stays 0.5
        let mappedSquare = CompositionAnalyzer.mapVisionRectToViewport(
            visionBox,
            sensorPortraitRatio: 0.75,
            viewportRatio: 1.0
        )
        XCTAssertEqual(mappedSquare.midX, 0.50, accuracy: 0.001)
        XCTAssertEqual(mappedSquare.midY, 0.50, accuracy: 0.001)
        XCTAssertEqual(mappedSquare.width, 0.50, accuracy: 0.001)
        XCTAssertEqual(mappedSquare.height, 0.50 / 0.75, accuracy: 0.005)

        // 3:4 sensor -> 9:16 viewport crops left/right -> width expands by 0.75 / 0.5625 = 1.333x while center stays 0.5
        let mapped916 = CompositionAnalyzer.mapVisionRectToViewport(
            visionBox,
            sensorPortraitRatio: 0.75,
            viewportRatio: 9.0 / 16.0
        )
        XCTAssertEqual(mapped916.midX, 0.50, accuracy: 0.001)
        XCTAssertEqual(mapped916.midY, 0.50, accuracy: 0.001)
        XCTAssertEqual(mapped916.width, 0.50 / (0.5625 / 0.75), accuracy: 0.005)
        XCTAssertEqual(mapped916.height, 0.50, accuracy: 0.001)
    }

    func testCompositionSmootherRequiresTwoAlignedFramesForStability() {
        let smoother = CompositionSmoother(alpha: 0.5, requiredStableFramesForAlignment: 2)
        let alignedFrame = CompositionSuggestion(
            suggestedCropRect: CGRect(x: 0.04, y: 0.04, width: 0.92, height: 0.92),
            hint: .aligned,
            isAligned: true,
            alignmentScore: 0.95,
            horizonAngleDegrees: 0.2,
            rawSnapshot: .empty
        )

        let first = smoother.smooth(alignedFrame)
        XCTAssertFalse(first.isAligned, "First aligned frame alone should wait for confirmation frame")

        let second = smoother.smooth(alignedFrame)
        XCTAssertTrue(second.isAligned, "Two consecutive aligned frames should confirm alignment")
        XCTAssertEqual(second.hint, .aligned)
    }
}
