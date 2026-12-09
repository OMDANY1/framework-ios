@preconcurrency import AVFoundation
import CoreImage
import CoreMedia
import ImageIO
import UIKit

/// AVFoundation camera pipeline supporting live viewfinder, manual ISO/shutter/EV/flash/focus (`lensPosition`),
/// Bayer RAW / Apple ProRAW (.dng) capture, and an automatic Simulator Demo Mode fallback.
final class CameraService: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var isAuthorized: Bool = false
    @Published var isUsingSimulatorFeed: Bool = false
    @Published var isRAWSupported: Bool = true
    @Published var isManualFocusSupported: Bool = true
    @Published var minISO: Double = 50
    @Published var maxISO: Double = 3200
    @Published var cameraPosition: AVCaptureDevice.Position = .back
    @Published var simulatorSceneName: String = "analog_sunlit_courtyard"

    var onLiveSettingsUpdate: ((CameraSettings) -> Void)?
    var onVideoFrame: ((CVPixelBuffer, CGImagePropertyOrientation) -> Void)?

    private let sessionQueue = DispatchQueue(label: "com.framework.camera.session", qos: .userInitiated)
    private let videoQueue = DispatchQueue(label: "com.framework.camera.video", qos: .userInteractive)
    private var lastTelemetrySampleTime: CFAbsoluteTime = 0

    private var videoInput: AVCaptureDeviceInput?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var activeDevice: AVCaptureDevice?

    private var captureCompletion: ((Result<CapturedShot, Error>) -> Void)?
    private var pendingRAWData: Data?
    private var pendingProcessedData: Data?
    private var pendingSettings: CameraSettings = .default
    private var pendingAspectRatio: AspectRatioOption = .threeFour

    private let simulatorScenes = [
        "analog_sunlit_courtyard",
        "analog_morning_window",
        "analog_coastal_dusk"
    ]
    private var simulatorIndex: Int = 0

    enum CameraError: LocalizedError {
        case captureFailed

        var errorDescription: String? {
            "Could not capture photograph."
        }
    }

    // MARK: - Lifecycle

    /// Starts the camera session assuming authorization has already been checked by PermissionsManager.
    func start() {
        #if targetEnvironment(simulator)
        activateSimulatorMode()
        #else
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            DispatchQueue.main.async {
                self.isAuthorized = false
            }
            return
        }
        DispatchQueue.main.async {
            self.isAuthorized = true
        }
        configureSession()
        #endif
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func activateSimulatorMode() {
        DispatchQueue.main.async {
            self.isAuthorized = true
            self.isUsingSimulatorFeed = true
            self.isRAWSupported = true
            self.isManualFocusSupported = true
            self.minISO = 50
            self.maxISO = 3200
            self.simulatorSceneName = self.simulatorScenes[self.simulatorIndex]
        }
    }

    private func configureSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo

            guard let device = self.discoverDevice(position: self.cameraPosition),
                  let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                return
            }

            if let oldInput = self.videoInput {
                self.session.removeInput(oldInput)
            }
            self.session.addInput(input)
            self.videoInput = input
            self.activeDevice = device

            if !self.session.outputs.contains(self.photoOutput), self.session.canAddOutput(self.photoOutput) {
                self.session.addOutput(self.photoOutput)
                self.photoOutput.isHighResolutionCaptureEnabled = true
                if self.photoOutput.isAppleProRAWSupported {
                    self.photoOutput.isAppleProRAWEnabled = true
                }
            }

            if !self.session.outputs.contains(self.videoOutput), self.session.canAddOutput(self.videoOutput) {
                self.videoOutput.alwaysDiscardsLateVideoFrames = true
                self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                self.session.addOutput(self.videoOutput)
            }

            self.session.commitConfiguration()

            let supportsRAW = !self.photoOutput.availableRawPhotoPixelFormatTypes.isEmpty ||
                self.photoOutput.isAppleProRAWSupported
            let supportsManualFocus = device.isLockingFocusWithCustomLensPositionSupported
            let minISOVal = Double(device.activeFormat.minISO)
            let maxISOVal = Double(device.activeFormat.maxISO)

            DispatchQueue.main.async {
                self.isUsingSimulatorFeed = false
                self.isRAWSupported = supportsRAW
                self.isManualFocusSupported = supportsManualFocus
                self.minISO = minISOVal
                self.maxISO = maxISOVal
            }

            self.session.startRunning()
        }
    }

    private func discoverDevice(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .back {
            if let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
                return triple
            }
            if let dualWide = AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back) {
                return dualWide
            }
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    // MARK: - Camera Controls

    func flipOrCycleScene() {
        if isUsingSimulatorFeed {
            simulatorIndex = (simulatorIndex + 1) % simulatorScenes.count
            simulatorSceneName = simulatorScenes[simulatorIndex]
            return
        }
        cameraPosition = (cameraPosition == .back) ? .front : .back
        configureSession()
    }

    func applyManualExposure(_ settings: CameraSettings) {
        guard !isUsingSimulatorFeed else { return }
        sessionQueue.async { [weak self] in
            guard let device = self?.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }

                if settings.isAutoISO && settings.isAutoShutter {
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                    let bias = Float(min(max(settings.exposureBias, Double(device.minExposureTargetBias)), Double(device.maxExposureTargetBias)))
                    device.setExposureTargetBias(bias, completionHandler: nil)
                } else if device.isExposureModeSupported(.custom) {
                    let targetISO = settings.isAutoISO
                        ? device.iso
                        : Float(min(max(settings.iso, Double(device.activeFormat.minISO)), Double(device.activeFormat.maxISO)))
                    let targetSec = settings.isAutoShutter
                        ? CMTimeGetSeconds(device.exposureDuration)
                        : min(max(settings.shutterSpeedSeconds, CMTimeGetSeconds(device.activeFormat.minExposureDuration)),
                              CMTimeGetSeconds(device.activeFormat.maxExposureDuration))
                    let duration = CMTime(seconds: targetSec, preferredTimescale: 1_000_000)
                    device.setExposureModeCustom(duration: duration, iso: targetISO, completionHandler: nil)
                }
            } catch {}
        }
    }

    /// Applies Auto Focus (`continuousAutoFocus`) or Manual Focus (`setFocusModeLocked(lensPosition:)`, 0.0 near ... 1.0 far).
    func applyManualFocus(_ settings: CameraSettings) {
        guard !isUsingSimulatorFeed else { return }
        sessionQueue.async { [weak self] in
            guard let device = self?.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }

                if settings.isAutoFocus {
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                } else if device.isLockingFocusWithCustomLensPositionSupported {
                    let position = Float(CameraSettings.clampedLensPosition(settings.lensPosition))
                    device.setFocusModeLocked(lensPosition: position, completionHandler: nil)
                }
            } catch {}
        }
    }

    func focus(at normalizedPoint: CGPoint) {
        guard !isUsingSimulatorFeed else { return }
        sessionQueue.async { [weak self] in
            guard let device = self?.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = normalizedPoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = normalizedPoint
                    device.exposureMode = .continuousAutoExposure
                }
            } catch {}
        }
    }

    // MARK: - Capture (RAW + Processed Pair or Simulator Demo Capture)

    func capture(
        settings: CameraSettings,
        aspectRatio: AspectRatioOption,
        completion: @escaping (Result<CapturedShot, Error>) -> Void
    ) {
        if isUsingSimulatorFeed {
            captureSimulatorShot(settings: settings, aspectRatio: aspectRatio, completion: completion)
            return
        }

        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.captureCompletion = completion
            self.pendingRAWData = nil
            self.pendingProcessedData = nil
            self.pendingSettings = settings
            self.pendingAspectRatio = aspectRatio

            let photoSettings: AVCapturePhotoSettings
            if settings.isRAWEnabled, let rawType = self.selectRAWPixelFormat() {
                photoSettings = AVCapturePhotoSettings(
                    rawPixelFormatType: rawType,
                    processedFormat: [AVVideoCodecKey: AVVideoCodecType.hevc]
                )
            } else if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                photoSettings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                photoSettings = AVCapturePhotoSettings()
            }

            let flash = self.avFlash(settings.flash)
            if self.photoOutput.supportedFlashModes.contains(flash) {
                photoSettings.flashMode = flash
            }
            photoSettings.isHighResolutionPhotoEnabled = true
            self.photoOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }

    private func captureSimulatorShot(
        settings: CameraSettings,
        aspectRatio: AspectRatioOption,
        completion: @escaping (Result<CapturedShot, Error>) -> Void
    ) {
        let assetName = simulatorScenes[simulatorIndex]
        guard let img = UIImage(named: assetName),
              let jpeg = img.jpegData(compressionQuality: 0.95) else {
            completion(.failure(CameraError.captureFailed))
            return
        }
        let shot = CapturedShot(
            id: UUID(),
            capturedAt: Date(),
            aspectRatio: aspectRatio,
            settings: settings,
            processedData: jpeg,
            rawTempURL: nil,
            simulatorAssetName: assetName
        )
        DispatchQueue.main.async {
            completion(.success(shot))
        }
    }

    private func selectRAWPixelFormat() -> OSType? {
        if photoOutput.isAppleProRAWSupported, photoOutput.isAppleProRAWEnabled {
            if let proRAW = photoOutput.availableRawPhotoPixelFormatTypes.first(where: {
                AVCapturePhotoOutput.isAppleProRAWPixelFormat($0)
            }) {
                return proRAW
            }
        }
        return photoOutput.availableRawPhotoPixelFormatTypes.first
    }

    private func avFlash(_ option: FlashOption) -> AVCaptureDevice.FlashMode {
        switch option {
        case .off: return .off
        case .auto: return .auto
        case .on: return .on
        }
    }
}

// MARK: - Live Telemetry Sampling

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            let orientation: CGImagePropertyOrientation = (cameraPosition == .front) ? .leftMirrored : .right
            onVideoFrame?(pixelBuffer, orientation)
        }

        let now = CFAbsoluteTimeGetCurrent()
        guard (now - lastTelemetrySampleTime) >= 0.20, let device = activeDevice else { return }
        lastTelemetrySampleTime = now

        var sample = pendingSettings
        sample.iso = Double(device.iso)
        sample.shutterSpeedSeconds = CMTimeGetSeconds(device.exposureDuration)
        sample.fStop = Double(device.lensAperture)
        sample.exposureBias = Double(device.exposureTargetBias)
        sample.lensPosition = Double(device.lensPosition)
        onLiveSettingsUpdate?(sample)
    }
}

// MARK: - Photo Capture Delegate

extension CameraService: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            DispatchQueue.main.async {
                self.captureCompletion?(.failure(error))
                self.captureCompletion = nil
            }
            return
        }
        guard let data = photo.fileDataRepresentation() else { return }
        if photo.isRawPhoto {
            pendingRAWData = data
        } else {
            pendingProcessedData = data
        }

        if let exif = photo.metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            if let isos = exif[kCGImagePropertyExifISOSpeedRatings as String] as? [Double], let iso = isos.first {
                pendingSettings.iso = iso
            }
            if let exp = exif[kCGImagePropertyExifExposureTime as String] as? Double {
                pendingSettings.shutterSpeedSeconds = exp
            }
            if let fNum = exif[kCGImagePropertyExifFNumber as String] as? Double {
                pendingSettings.fStop = fNum
            }
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if let error {
            DispatchQueue.main.async {
                self.captureCompletion?(.failure(error))
                self.captureCompletion = nil
            }
            return
        }

        guard let processed = pendingProcessedData ?? pendingRAWData else {
            DispatchQueue.main.async {
                self.captureCompletion?(.failure(CameraError.captureFailed))
                self.captureCompletion = nil
            }
            return
        }

        let shotID = UUID()
        var rawURL: URL? = nil
        if let rawData = pendingRAWData {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("framework_\(shotID.uuidString).dng")
            if (try? rawData.write(to: url, options: .atomic)) != nil {
                rawURL = url
            }
        }

        let shot = CapturedShot(
            id: shotID,
            capturedAt: Date(),
            aspectRatio: pendingAspectRatio,
            settings: pendingSettings,
            processedData: processed,
            rawTempURL: rawURL,
            simulatorAssetName: nil
        )
        let completion = captureCompletion
        captureCompletion = nil
        DispatchQueue.main.async {
            completion?(.success(shot))
        }
    }
}
