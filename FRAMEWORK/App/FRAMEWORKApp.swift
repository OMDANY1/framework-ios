import SwiftUI

@main
struct FRAMEWORKApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(MinimalFilmTheme.amber)
        }
    }
}
