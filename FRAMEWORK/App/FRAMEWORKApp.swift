import SwiftUI

@main
struct FRAMEWORKApp: App {
    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var body: some Scene {
        WindowGroup {
            if isRunningUnitTests {
                Color.clear
            } else {
                RootView()
                    .preferredColorScheme(.dark)
                    .tint(MinimalFilmTheme.amber)
            }
        }
    }
}
