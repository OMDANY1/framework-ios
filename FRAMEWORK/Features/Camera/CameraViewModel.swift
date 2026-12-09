import Combine
import CoreGraphics
import SwiftUI
import UIKit

/// MVVM ViewModel for Camera screen: viewfinder aspect ratios, Auto Frame Vision coach,
/// manual exposure & focus controls, RAW toggle, camera permission lifecycle, and shutter release.
@MainActor
final class CameraViewModel: ObservableObject {
    @Published var aspectRatio: AspectRatioOption = .threeFour
    @Published var settings: CameraSettings = .default
    @Published var showGrid: Bool = true
    @Published var showManualControls: Bool = false
    @Published var showSettings: Bool = false
    @Published var showVisionDebugOverlay: Bool = false

    @Published var isAutoFrameEnabled: Bool = false
    @Published var suggestion: CompositionSuggestion = .idle
    @Published var isFrameAligned: Bool = false

    @Published var isCapturing: Bool = false
    @Published var shutterCurtainOpacity: Double = 0
    @Published var focusPoint: CGPoint?
    @Published var lastCapturedThumbnail: UIImage?
    @Published var errorMessage: String?

    let cameraService: CameraService
    let permissions: PermissionsManager
    let visionService: AutoFrameVisionService

    private var wasAligned: Bool = false
    private var lastAlignedHapticTime: CFAbsoluteTime = 0
    private var cancellables = Set<AnyCancellable>()

    init(
        cameraService: CameraService = CameraService(),
        permissions: PermissionsManager? = nil,
        visionService: AutoFrameVisionService = AutoFrameVisionService()
    ) {
        self.cameraService = cameraService
        self.permissions = permissions ?? PermissionsManager()
        self.visionService = visionService
        bindServices()
    }

    private func bindServices() {
        cameraService.onVideoFrame = { [weak self] pixelBuffer, orientation in
            self?.visionService.processFrame(pixelBuffer, orientation: orientation)
        }

        cameraService.onLiveSettingsUpdate = { [weak self] sample in
            Task { @MainActor in
                guard let self else { return }
                if self.settings.isAutoISO {
                    self.settings.iso = sample.iso
                }
                if self.settings.isAutoShutter {
                    self.settings.shutterSpeedSeconds = sample.shutterSpeedSeconds
                }
                if self.settings.isAutoFocus {
                    self.settings.lensPosition = sample.lensPosition
                }
                self.settings.fStop = sample.fStop
            }
        }

        visionService.onSuggestionUpdated = { [weak self] nextSuggestion in
            guard let self else { return }
            let nowAligned = self.isAutoFrameEnabled && nextSuggestion.isAligned
            let now = CFAbsoluteTimeGetCurrent()
            if nowAligned && !self.wasAligned && (now - self.lastAlignedHapticTime) >= 0.85 {
                self.lastAlignedHapticTime = now
                HapticsManager.shared.aligned()
            }
            self.wasAligned = nowAligned
            withAnimation(MinimalFilmTheme.springSubtle) {
                self.suggestion = nextSuggestion
                self.isFrameAligned = nowAligned
            }
        }

        cameraService.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        permissions.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    func onAppear() {
        permissions.refresh()
        if permissions.cameraState.isGranted {
            cameraService.start()
        }
    }

    func refreshPermissionAndStart() {
        permissions.refresh()
        if permissions.cameraState.isGranted {
            cameraService.start()
        } else {
            cameraService.stop()
        }
    }

    /// Explicitly triggered only by user action (never called automatically during init or launch).
    func requestCameraPermissionFromUserAction() {
        Task {
            let state = await permissions.requestCameraAccess()
            if state.isGranted {
                cameraService.start()
            } else {
                cameraService.stop()
            }
        }
    }

    func onDisappear() {
        visionService.setEnabled(false)
        cameraService.stop()
    }

    // MARK: - Auto Frame Coach

    func toggleAutoFrame() {
        HapticsManager.shared.selection()
        withAnimation(MinimalFilmTheme.springCalm) {
            isAutoFrameEnabled.toggle()
            if !isAutoFrameEnabled {
                suggestion = .idle
                isFrameAligned = false
                wasAligned = false
            }
        }
        visionService.setEnabled(isAutoFrameEnabled)
        if isAutoFrameEnabled {
            analyzeSimulatorSceneIfNeeded()
        }
    }

    func updateViewportRatio(_ actualViewportRatio: CGFloat) {
        visionService.setAspectRatio(aspectRatio, viewportRatioOverride: actualViewportRatio)
    }

    private func analyzeSimulatorSceneIfNeeded() {
        guard isAutoFrameEnabled,
              cameraService.isUsingSimulatorFeed,
              let cgImage = UIImage(named: cameraService.simulatorSceneName)?.cgImage else {
            return
        }
        visionService.analyzeStaticImage(cgImage, aspectRatio: aspectRatio)
    }

    // MARK: - Exposure & Focus Controls

    func selectAspectRatio(_ ratio: AspectRatioOption) {
        guard aspectRatio != ratio else { return }
        HapticsManager.shared.selection()
        withAnimation(MinimalFilmTheme.springCalm) {
            aspectRatio = ratio
        }
        visionService.setAspectRatio(ratio, viewportRatioOverride: nil)
        analyzeSimulatorSceneIfNeeded()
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

    func setLensPosition(_ value: Double) {
        settings.isAutoFocus = false
        settings.lensPosition = CameraSettings.clampedLensPosition(value)
        cameraService.applyManualFocus(settings)
    }

    func toggleAutoFocus() {
        HapticsManager.shared.selection()
        settings.isAutoFocus.toggle()
        cameraService.applyManualFocus(settings)
    }

    func resetManualExposure() {
        HapticsManager.shared.tap()
        settings.isAutoISO = true
        settings.isAutoShutter = true
        settings.isAutoFocus = true
        settings.exposureBias = 0.0
        cameraService.applyManualExposure(settings)
        cameraService.applyManualFocus(settings)
    }

    func flipOrCycleScene() {
        HapticsManager.shared.tap()
        cameraService.flipOrCycleScene()
        if isAutoFrameEnabled {
            analyzeSimulatorSceneIfNeeded()
        }
    }

    func focus(normalized: CGPoint, viewLocation: CGPoint) {
        HapticsManager.shared.tap()
        settings.isAutoFocus = true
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
        guard !isCapturing, permissions.cameraState.isGranted else { return }
        isCapturing = true
        HapticsManager.shared.shutter()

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
