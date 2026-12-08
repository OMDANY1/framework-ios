import CoreImage
import SwiftUI
import UIKit

/// MVVM ViewModel for Phase 1 Film Picker: develops real captured shots with 3 live film looks
/// (Color Negative, Portrait 400, Mono) and saves full-resolution developed prints to the Camera Roll.
@MainActor
final class FilmPickerViewModel: ObservableObject {
    let shot: CapturedShot

    @Published var selectedLook: FilmLook? = FilmLook.phase1Looks.first
    @Published var strength: Double = 0.85
    @Published var previewImage: UIImage?
    @Published var originalImage: UIImage?
    @Published var thumbnails: [String: UIImage] = [:]
    @Published var isComparingOriginal: Bool = false

    @Published var isSaving: Bool = false
    @Published var hasSavedCurrentLook: Bool = false
    @Published var showPhotoPermissionFallback: Bool = false
    @Published var toastMessage: String?
    @Published var toastIsError: Bool = false

    let permissions: PermissionsManager
    private let renderEngine: FilmRenderEngine
    private let exporter: CameraRollExporter
    private var sourceCI: CIImage?
    private var renderTask: Task<Void, Never>?

    init(
        shot: CapturedShot,
        renderEngine: FilmRenderEngine,
        exporter: CameraRollExporter,
        permissions: PermissionsManager
    ) {
        self.shot = shot
        self.renderEngine = renderEngine
        self.exporter = exporter
        self.permissions = permissions
    }

    func load() {
        let captured = shot
        let engine = renderEngine

        Task.detached(priority: .userInitiated) { [weak self] in
            guard let source = engine.loadSourceCIImage(from: captured, maxDimension: 1440) else { return }
            let origImg = engine.render(
                source: source,
                aspectRatio: captured.aspectRatio,
                look: nil,
                strength: 0
            )

            await MainActor.run {
                guard let self else { return }
                self.sourceCI = source
                self.originalImage = origImg
                self.schedulePreviewRender()
            }

            // Build live film-strip thumbnails on the actual captured photo
            var map: [String: UIImage] = [:]
            if let rawThumb = engine.renderThumbnail(source: source, aspectRatio: captured.aspectRatio, look: nil) {
                map["original"] = rawThumb
            }
            for look in FilmLook.phase1Looks {
                if let thumb = engine.renderThumbnail(source: source, aspectRatio: captured.aspectRatio, look: look) {
                    map[look.id] = thumb
                }
            }
            let finished = map
            await MainActor.run {
                self?.thumbnails = finished
            }
        }
    }

    func selectLook(_ look: FilmLook?) {
        HapticsManager.shared.selection()
        selectedLook = look
        hasSavedCurrentLook = false
        schedulePreviewRender()
    }

    func updateStrength(_ newStrength: Double) {
        strength = newStrength
        hasSavedCurrentLook = false
        schedulePreviewRender()
    }

    func saveToCameraRoll() {
        guard !isSaving else { return }
        isSaving = true
        HapticsManager.shared.tap()

        let captured = shot
        let look = selectedLook
        let lookStrength = strength
        let engine = renderEngine
        let seed = Double(abs(captured.id.hashValue % 1000)) * 0.11 + 1.0

        Task {
            defer { isSaving = false }

            let photoPermission = await permissions.requestPhotoAddAccess()
            guard photoPermission.isGranted else {
                HapticsManager.shared.error()
                showPhotoPermissionFallback = true
                return
            }

            // Full native resolution render (from RAW via CIRAWFilter when available)
            let fullResImage: UIImage? = await Task.detached(priority: .userInitiated) {
                guard let fullSource = engine.loadSourceCIImage(from: captured, maxDimension: nil) else {
                    return nil
                }
                return engine.render(
                    source: fullSource,
                    aspectRatio: captured.aspectRatio,
                    look: look,
                    strength: lookStrength,
                    seed: seed
                )
            }.value

            guard let developed = fullResImage else {
                showToast("Could not develop photograph.", isError: true)
                return
            }

            do {
                try await exporter.save(image: developed)
                hasSavedCurrentLook = true
                HapticsManager.shared.success()
                showToast("Saved to Camera Roll", isError: false)
            } catch CameraRollExporter.ExportError.permissionDenied {
                HapticsManager.shared.error()
                permissions.refresh()
                showPhotoPermissionFallback = true
            } catch {
                HapticsManager.shared.error()
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    private func schedulePreviewRender() {
        guard let source = sourceCI else { return }
        let look = selectedLook
        let currentStrength = strength
        let aspect = shot.aspectRatio
        let engine = renderEngine
        let seed = Double(abs(shot.id.hashValue % 1000)) * 0.11 + 1.0

        renderTask?.cancel()
        renderTask = Task.detached(priority: .userInitiated) { [weak self] in
            try? await Task.sleep(nanoseconds: 14_000_000)
            if Task.isCancelled { return }
            let rendered = engine.render(
                source: source,
                aspectRatio: aspect,
                look: look,
                strength: currentStrength,
                seed: seed
            )
            if Task.isCancelled { return }
            await MainActor.run {
                self?.previewImage = rendered
            }
        }
    }

    private func showToast(_ message: String, isError: Bool) {
        toastIsError = isError
        withAnimation(MinimalFilmTheme.springCalm) {
            toastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.3) { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) {
                self?.toastMessage = nil
            }
        }
    }
}
