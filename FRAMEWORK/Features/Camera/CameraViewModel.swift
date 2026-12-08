import Combine
import CoreGraphics
import SwiftUI
import UIKit

/// MVVM ViewModel for Phase 1 Camera screen: viewfinder aspect ratios, manual exposure controls,
/// RAW toggle, tap-to-focus, and shutter release.
@MainActor
final class CameraViewModel: ObservableObject {
    @Published var aspectRatio: AspectRatioOption = .threeFour
    @Published var settings: CameraSettings = .default
    @Published var showGrid: Bool = true
    @Published var showManualControls: Bool = false
    @Published var isFrameAligned: Bool = true // Phase 2 Vision coach will drive this dynamically
    @Published var isCapturing: Bool = false
    @Published var shutterCurtainOpacity: Double = 0
    @Published var focusPoint: CGPoint?
    @Published var lastCapturedThumbnail: UIImage?
    @Published var errorMessage: String?

    let cameraService: CameraService
    private var cancellables = Set<AnyCancellable>()

    init(cameraService: CameraService = CameraService()) {
        self.cameraService = cameraService
        bindService()
    }

    private func bindService() {
        cameraService.onLiveSettingsUpdate = { [weak self] sample in
            Task { @MainActor in
                guard let self else { return }
                if self.settings.isAutoISO {
                    self.settings.iso = sample.iso
                }
                if self.settings.isAutoShutter {
                    self.settings.shutterSpeedSeconds = sample.shutterSpeedSeconds
                }
                self.settings.fStop = sample.fStop
            }
        }

        cameraService.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    func onAppear() {
        cameraService.start()
    }

    func onDisappear() {
        cameraService.stop()
    }

    // MARK: - Controls

    func selectAspectRatio(_ ratio: AspectRatioOption) {
        guard aspectRatio != ratio else { return }
        HapticsManager.shared.selection()
        withAnimation(MinimalFilmTheme.springCalm) {
            aspectRatio = ratio
        }
    }

    func toggleRAW() {
        HapticsManager.shared.selection()
        settings.isRAWEnabled.toggle()
    }

    func cycleFlash() {
        HapticsManager.shared.selection()
        settings.flash = settings.flash.next
    }

    func toggleGrid() {
        HapticsManager.shared.selection()
        withAnimation(MinimalFilmTheme.springSubtle) {
            showGrid.toggle()
        }
    }

    func setISO(_ iso: Double) {
        settings.isAutoISO = false
        settings.iso = iso
        cameraService.applyManualExposure(settings)
    }

    func toggleAutoISO() {
        HapticsManager.shared.selection()
        settings.isAutoISO.toggle()
        cameraService.applyManualExposure(settings)
    }

    func setShutterSpeed(_ seconds: Double) {
        settings.isAutoShutter = false
        settings.shutterSpeedSeconds = seconds
        cameraService.applyManualExposure(settings)
    }

    func toggleAutoShutter() {
        HapticsManager.shared.selection()
        settings.isAutoShutter.toggle()
        cameraService.applyManualExposure(settings)
    }

    func setExposureBias(_ ev: Double) {
        settings.exposureBias = ev
        cameraService.applyManualExposure(settings)
    }

    func resetManualExposure() {
        HapticsManager.shared.tap()
        settings.isAutoISO = true
        settings.isAutoShutter = true
        settings.exposureBias = 0.0
        cameraService.applyManualExposure(settings)
    }

    func flipOrCycleScene() {
        HapticsManager.shared.tap()
        cameraService.flipOrCycleScene()
    }

    func focus(normalized: CGPoint, viewLocation: CGPoint) {
        HapticsManager.shared.tap()
        cameraService.focus(at: normalized)
        withAnimation(MinimalFilmTheme.springSubtle) {
            focusPoint = viewLocation
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) {
                self?.focusPoint = nil
            }
        }
    }

    // MARK: - Capture

    func capture(onCaptured: @escaping (CapturedShot) -> Void) {
        guard !isCapturing else { return }
        isCapturing = true
        HapticsManager.shared.shutter()

        // Calm analog mechanical shutter curtain dip
        shutterCurtainOpacity = 0.82
        withAnimation(.easeOut(duration: 0.18)) {
            shutterCurtainOpacity = 0
        }

        let currentSettings = settings
        let currentAspect = aspectRatio

        cameraService.capture(settings: currentSettings, aspectRatio: currentAspect) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.isCapturing = false
                switch result {
                case .success(let shot):
                    if let uiImg = UIImage(data: shot.processedData) {
                        self.lastCapturedThumbnail = uiImg
                    }
                    onCaptured(shot)
                case .failure(let error):
                    HapticsManager.shared.error()
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
}
