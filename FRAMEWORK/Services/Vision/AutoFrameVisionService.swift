import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Vision

/// Throttled (4 Hz, 3–5 analyses/sec) background Vision coordinator for Auto Frame.
/// Drops frames immediately when busy or inside the throttle window so AVCaptureSession's
/// pixel buffer pool is never starved and the 60fps camera preview is never blocked.
final class AutoFrameVisionService {
    /// 4 analyses per second (within the 3–5 Hz budget).
    private let minAnalysisInterval: CFAbsoluteTime = 0.25
    private let visionQueue = DispatchQueue(label: "com.framework.vision.autoframe", qos: .userInitiated)

    private let analyzer: CompositionAnalyzer
    private let smoother: CompositionSmoother

    private let stateLock = NSLock()
    private var isEnabled: Bool = false
    private var isBusy: Bool = false
    private var lastAnalysisStart: CFAbsoluteTime = 0
    private var previousCompletedTime: CFAbsoluteTime = 0
    private var activeAspectRatio: AspectRatioOption = .threeFour
    private var viewportAspectOverride: CGFloat?

    var onSuggestionUpdated: ((CompositionSuggestion) -> Void)?

    init(
        analyzer: CompositionAnalyzer = CompositionAnalyzer(),
        smoother: CompositionSmoother = CompositionSmoother()
    ) {
        self.analyzer = analyzer
        self.smoother = smoother
    }

    // MARK: - Control

    func setEnabled(_ enabled: Bool) {
        stateLock.lock()
        isEnabled = enabled
        if !enabled {
            previousCompletedTime = 0
        }
        stateLock.unlock()

        visionQueue.async { [weak self] in
            guard let self else { return }
            self.smoother.reset()
            if !enabled {
                DispatchQueue.main.async {
                    self.onSuggestionUpdated?(.idle)
                }
            }
        }
    }

    func setAspectRatio(_ ratio: AspectRatioOption, viewportRatioOverride: CGFloat? = nil) {
        stateLock.lock()
        activeAspectRatio = ratio
        viewportAspectOverride = viewportRatioOverride
        stateLock.unlock()

        visionQueue.async { [weak self] in
            self?.smoother.reset()
        }
    }

    // MARK: - Live Video Frame Entry Point (Called on AVCaptureVideoDataOutput queue)

    func processFrame(
        _ pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation
    ) {
        let now = CFAbsoluteTimeGetCurrent()

        stateLock.lock()
        guard isEnabled, !isBusy, (now - lastAnalysisStart) >= minAnalysisInterval else {
            stateLock.unlock()
            return
        }
        isBusy = true
        lastAnalysisStart = now
        let ratio = activeAspectRatio
        let customViewportRatio = viewportAspectOverride
        stateLock.unlock()

        let rawW = CVPixelBufferGetWidth(pixelBuffer)
        let rawH = CVPixelBufferGetHeight(pixelBuffer)
        let uprightW = CGFloat(min(rawW, rawH))
        let uprightH = CGFloat(max(rawW, rawH))
        let sensorPortraitRatio = uprightH > 0 ? (uprightW / uprightH) : 0.75
        let viewportRatio = customViewportRatio ?? ratio.ratio

        visionQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.lock()
                self.isBusy = false
                self.stateLock.unlock()
            }

            let t0 = CFAbsoluteTimeGetCurrent()
            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: orientation,
                options: [:]
            )
            self.runRequests(
                with: handler,
                sensorPortraitRatio: sensorPortraitRatio,
                viewportRatio: viewportRatio,
                aspectRatio: ratio,
                startedAt: t0
            )
        }
    }

    /// Runs a single background Vision analysis on a static CGImage (used by Simulator Demo Mode).
    func analyzeStaticImage(_ cgImage: CGImage, aspectRatio: AspectRatioOption) {
        stateLock.lock()
        guard isEnabled else {
            stateLock.unlock()
            return
        }
        let customViewportRatio = viewportAspectOverride
        stateLock.unlock()

        let sensorPortraitRatio = cgImage.height > 0
            ? CGFloat(cgImage.width) / CGFloat(cgImage.height)
            : 0.75
        let viewportRatio = customViewportRatio ?? aspectRatio.ratio

        visionQueue.async { [weak self] in
            guard let self else { return }
            let t0 = CFAbsoluteTimeGetCurrent()
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
            self.runRequests(
                with: handler,
                sensorPortraitRatio: sensorPortraitRatio,
                viewportRatio: viewportRatio,
                aspectRatio: aspectRatio,
                startedAt: t0
            )
        }
    }

    // MARK: - Vision Request Batch

    private func runRequests(
        with handler: VNImageRequestHandler,
        sensorPortraitRatio: CGFloat,
        viewportRatio: CGFloat,
        aspectRatio: AspectRatioOption,
        startedAt: CFAbsoluteTime
    ) {
        let saliencyRequest = VNGenerateAttentionBasedSaliencyImageRequest()
        let faceRequest = VNDetectFaceRectanglesRequest()
        let humanRequest = VNDetectHumanRectanglesRequest()
        humanRequest.upperBodyOnly = false
        let horizonRequest = VNDetectHorizonRequest()

        do {
            try handler.perform([saliencyRequest, faceRequest, humanRequest, horizonRequest])
        } catch {
            return
        }

        let mapRect: (CGRect) -> CGRect = { visionRect in
            CompositionAnalyzer.mapVisionRectToViewport(
                visionRect,
                sensorPortraitRatio: sensorPortraitRatio,
                viewportRatio: viewportRatio
            )
        }

        let salientBoxes: [CGRect] = (saliencyRequest.results?.first?.salientObjects ?? [])
            .map { mapRect($0.boundingBox) }
            .filter { $0.width > 0.02 && $0.height > 0.02 }

        let faceBoxes: [CGRect] = (faceRequest.results ?? [])
            .map { mapRect($0.boundingBox) }
            .filter { $0.width > 0.02 && $0.height > 0.02 }

        let humanBoxes: [CGRect] = (humanRequest.results ?? [])
            .map { mapRect($0.boundingBox) }
            .filter { $0.width > 0.02 && $0.height > 0.02 }

        var horizonDeg: Double? = nil
        var horizonConf: Double = 0
        if let horizonObs = horizonRequest.results?.first {
            horizonDeg = Double(horizonObs.angle) * 180.0 / .pi
            horizonConf = Double(horizonObs.confidence)
        }

        let completedAt = CFAbsoluteTimeGetCurrent()
        let durationMS = (completedAt - startedAt) * 1000.0

        stateLock.lock()
        let stillEnabled = isEnabled
        let measuredHz: Double
        if previousCompletedTime > 0 && (completedAt - previousCompletedTime) > 0.01 {
            measuredHz = 1.0 / (completedAt - previousCompletedTime)
        } else {
            measuredHz = 0
        }
        previousCompletedTime = completedAt
        stateLock.unlock()

        guard stillEnabled else { return }

        let snapshot = VisionSceneSnapshot(
            salientBoxes: salientBoxes,
            faceBoxes: faceBoxes,
            humanBoxes: humanBoxes,
            horizonAngleDegrees: horizonDeg,
            horizonConfidence: horizonConf,
            analysisDurationMS: durationMS,
            analysisHz: measuredHz
        )

        let rawSuggestion = analyzer.analyze(snapshot: snapshot, aspectRatio: aspectRatio)
        let smoothed = smoother.smooth(rawSuggestion)

        DispatchQueue.main.async {
            self.onSuggestionUpdated?(smoothed)
        }
    }
}
