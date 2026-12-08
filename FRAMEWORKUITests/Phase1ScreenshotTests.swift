import XCTest

/// Automated XCUITest suite capturing full-device iOS Simulator screenshots of all Phase 1 screens.
final class Phase1ScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCapturePhase1Screens() throws {
        let targets: [(arg: String, name: String, settle: TimeInterval)] = [
            ("camera", "01_Camera_Viewfinder", 1.5),
            ("manual", "02_Camera_ManualControls", 1.5),
            ("filmpicker", "03_Film_Picker", 1.8)
        ]

        for entry in targets {
            let app = XCUIApplication()
            app.launchArguments = ["--phase1-screen=\(entry.arg)"]
            app.launch()

            Thread.sleep(forTimeInterval: entry.settle)

            let shot = XCUIScreen.main.screenshot()
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = entry.name
            attachment.lifetime = .keepAlways
            add(attachment)

            app.terminate()
        }
    }
}
