import SwiftUI
import UIKit

/// Phase 1 root coordinator connecting CameraView -> FilmPickerView,
/// plus deterministic launch-argument routing for automated Simulator screenshot tests.
struct RootView: View {
    @StateObject private var permissions: PermissionsManager
    @StateObject private var cameraViewModel: CameraViewModel
    @State private var activeShot: CapturedShot?

    private let renderEngine = FilmRenderEngine()
    private let exporter = CameraRollExporter()

    @MainActor
    init() {
        let perms = PermissionsManager()
        _permissions = StateObject(wrappedValue: perms)
        _cameraViewModel = StateObject(wrappedValue: CameraViewModel(permissions: perms))
    }

    var body: some View {
        ZStack {
            CameraView(viewModel: cameraViewModel) { shot in
                withAnimation(MinimalFilmTheme.springCalm) {
                    activeShot = shot
                }
            }
            .zIndex(0)

            if let shot = activeShot {
                FilmPickerView(
                    shot: shot,
                    renderEngine: renderEngine,
                    exporter: exporter,
                    permissions: permissions
                ) {
                    withAnimation(MinimalFilmTheme.springCalm) {
                        activeShot = nil
                    }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(1)
            }
        }
        .background(MinimalFilmTheme.background.ignoresSafeArea())
        .onAppear {
            applyLaunchScreenArgumentIfPresent()
        }
    }

    private func applyLaunchScreenArgumentIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.first(where: { $0.hasPrefix("--phase1-screen=") }) else { return }
        let target = String(flag.dropFirst("--phase1-screen=".count))

        switch target {
        case "camera":
            activeShot = nil
            cameraViewModel.showManualControls = false
        case "manual":
            activeShot = nil
            cameraViewModel.showManualControls = true
        case "filmpicker":
            cameraViewModel.showManualControls = false
            if let img = UIImage(named: "analog_sunlit_courtyard"),
               let data = img.jpegData(compressionQuality: 0.94) {
                activeShot = CapturedShot(
                    id: UUID(),
                    capturedAt: Date(),
                    aspectRatio: .threeFour,
                    settings: CameraSettings(
                        iso: 400,
                        shutterSpeedSeconds: 1.0 / 250.0,
                        fStop: 2.0,
                        exposureBias: -0.3,
                        focalLengthMM: 28,
                        lensName: "28mm f/2.0",
                        flash: .off,
                        isRAWEnabled: true,
                        isAutoISO: false,
                        isAutoShutter: false
                    ),
                    processedData: data,
                    rawTempURL: nil,
                    simulatorAssetName: "analog_sunlit_courtyard"
                )
            }
        default:
            break
        }
    }
}
