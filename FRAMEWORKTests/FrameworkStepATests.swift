import AVFoundation
import CoreGraphics
import Photos
import XCTest
@testable import FRAMEWORK

final class FrameworkStepATests: XCTestCase {
    func testCameraLayoutMetricsClosesGapAboveInfoBar() {
        let screenSize = CGSize(width: 430, height: 932)
        let topReserved: CGFloat = 113
        let bottomReserved: CGFloat = 200
        let infoBarTopY = screenSize.height - bottomReserved

        for ratio in [AspectRatioOption.threeFour, .fourFive] {
            let rect = CameraLayoutMetrics.viewportRect(
                in: screenSize,
                aspectRatio: ratio,
                topReserved: topReserved,
                bottomReserved: bottomReserved
            )
            let gap = infoBarTopY - rect.maxY
            XCTAssertGreaterThanOrEqual(rect.minY, topReserved, "\(ratio.label) should not overlap top bar")
            XCTAssertEqual(gap, CameraLayoutMetrics.bottomInfoBarGap, accuracy: 1.5, "\(ratio.label) should sit flush above the info bar")
        }

        let squareRect = CameraLayoutMetrics.viewportRect(
            in: screenSize,
            aspectRatio: .square,
            topReserved: topReserved,
            bottomReserved: bottomReserved
        )
        XCTAssertEqual(squareRect.width / squareRect.height, 1.0, accuracy: 0.01)
        XCTAssertLessThanOrEqual(squareRect.maxY, infoBarTopY - CameraLayoutMetrics.bottomInfoBarGap + 1.0)

        let fullRect = CameraLayoutMetrics.viewportRect(
            in: screenSize,
            aspectRatio: .nineSixteen,
            topReserved: topReserved,
            bottomReserved: bottomReserved
        )
        XCTAssertEqual(fullRect, CGRect(origin: .zero, size: screenSize))
    }

    func testManualFocusFormattingAndClamping() {
        var settings = CameraSettings.default
        XCTAssertTrue(settings.isAutoFocus)
        XCTAssertEqual(settings.formattedFocus, "AF")
        XCTAssertFalse(settings.hasManualOverrides)

        settings.isAutoFocus = false
        settings.lensPosition = 0.0
        XCTAssertEqual(settings.formattedFocus, "MF NEAR")
        XCTAssertTrue(settings.hasManualOverrides)

        settings.lensPosition = 0.42
        XCTAssertEqual(settings.formattedFocus, "MF 0.42")

        settings.lensPosition = 1.0
        XCTAssertEqual(settings.formattedFocus, "MF ∞")

        XCTAssertEqual(CameraSettings.clampedLensPosition(-0.5), 0.0)
        XCTAssertEqual(CameraSettings.clampedLensPosition(1.8), 1.0)
    }

    func testPermissionStateMappingAndFallbackTriggers() {
        XCTAssertEqual(PermissionState.from(avStatus: .authorized), .authorized)
        XCTAssertEqual(PermissionState.from(avStatus: .denied), .denied)
        XCTAssertEqual(PermissionState.from(avStatus: .restricted), .restricted)
        XCTAssertEqual(PermissionState.from(avStatus: .notDetermined), .notDetermined)

        XCTAssertEqual(PermissionState.from(phStatus: .authorized), .authorized)
        XCTAssertEqual(PermissionState.from(phStatus: .limited), .limited)
        XCTAssertEqual(PermissionState.from(phStatus: .denied), .denied)
        XCTAssertEqual(PermissionState.from(phStatus: .restricted), .restricted)
        XCTAssertEqual(PermissionState.from(phStatus: .notDetermined), .notDetermined)

        XCTAssertTrue(PermissionState.authorized.isGranted)
        XCTAssertTrue(PermissionState.limited.isGranted)
        XCTAssertFalse(PermissionState.denied.isGranted)
        XCTAssertFalse(PermissionState.restricted.isGranted)

        XCTAssertTrue(PermissionState.denied.needsFallbackScreen)
        XCTAssertTrue(PermissionState.restricted.needsFallbackScreen)
        XCTAssertFalse(PermissionState.authorized.needsFallbackScreen)
        XCTAssertFalse(PermissionState.limited.needsFallbackScreen)
        XCTAssertFalse(PermissionState.notDetermined.needsFallbackScreen)
        XCTAssertTrue(PermissionState.notDetermined.needsUserPrompt)
        XCTAssertFalse(PermissionState.authorized.needsUserPrompt)
    }
}
