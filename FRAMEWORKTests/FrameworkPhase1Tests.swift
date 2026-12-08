import CoreImage
import XCTest
@testable import FRAMEWORK

final class FrameworkPhase1Tests: XCTestCase {
    func testAspectRatioCropRectMatchesTargetRatio() {
        let sourceExtent = CGRect(x: 0, y: 0, width: 1200, height: 1600)

        for option in AspectRatioOption.allCases {
            let crop = option.cropRect(in: sourceExtent)
            XCTAssertTrue(sourceExtent.contains(crop), "Crop \(crop) should stay inside \(sourceExtent)")
            let actualRatio = crop.width / crop.height
            XCTAssertEqual(actualRatio, option.ratio, accuracy: 0.01, "Ratio mismatch for \(option.label)")
        }
    }

    func testCameraSettingsTelemetryFormatting() {
        var settings = CameraSettings.default
        settings.iso = 800
        settings.shutterSpeedSeconds = 1.0 / 250.0
        settings.fStop = 2.0
        settings.exposureBias = -0.3

        XCTAssertEqual(settings.formattedISO, "ISO 800")
        XCTAssertEqual(settings.formattedShutter, "1/250")
        XCTAssertEqual(settings.formattedAperture, "f/2.0")
        XCTAssertEqual(settings.formattedEV, "-0.3 EV")
        XCTAssertEqual(settings.telemetrySummary, "ISO 800 · 1/250s · f/2.0 · -0.3 EV")
    }

    func testPhase1FilmLooksCatalog() {
        let looks = FilmLook.phase1Looks
        XCTAssertEqual(looks.count, 3)
        XCTAssertEqual(Set(looks.map(\.id)).count, 3)
        XCTAssertNotNil(FilmLook.look(id: "color_negative"))
        XCTAssertNotNil(FilmLook.look(id: "portrait_400"))
        XCTAssertNotNil(FilmLook.look(id: "mono"))
        XCTAssertNil(FilmLook.look(id: "unknown_id"))
    }

    func testFilmRenderEngineOutputsCroppedImageForAllPhase1Looks() throws {
        #if targetEnvironment(simulator)
        // Metal compute shaders (AnalogFilmProcessor) must be run on a real physical iPhone.
        throw XCTSkip("Metal FilmRenderEngine render test is skipped on iOS Simulator and must be run on a real device.")
        #else
        let engine = FilmRenderEngine()
        let baseCI = CIImage(color: CIColor(red: 0.72, green: 0.56, blue: 0.42, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: 120, height: 160))

        for look in FilmLook.phase1Looks {
            let rendered = engine.render(
                source: baseCI,
                aspectRatio: .square,
                look: look,
                strength: 0.85,
                seed: 1.0
            )
            XCTAssertNotNil(rendered, "Render failed for look \(look.name)")
            if let cg = rendered?.cgImage {
                XCTAssertEqual(cg.width, 120)
                XCTAssertEqual(cg.height, 120)
            }
        }
        #endif
    }
}
