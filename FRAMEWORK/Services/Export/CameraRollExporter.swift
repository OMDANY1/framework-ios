import Photos
import UIKit

/// Saves developed full-resolution photographs cleanly to the iOS Camera Roll via PhotoKit.
@MainActor
final class CameraRollExporter {
    enum ExportError: LocalizedError {
        case permissionDenied
        case encodingFailed
        case saveFailed(String)

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Photos access is required to save images. Enable it in Settings."
            case .encodingFailed:
                return "Unable to encode the developed photograph."
            case .saveFailed(let reason):
                return reason
            }
        }
    }

    func save(image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw ExportError.permissionDenied
        }

        guard let jpegData = image.jpegData(compressionQuality: 0.95) else {
            throw ExportError.encodingFailed
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: jpegData, options: nil)
            }) { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ExportError.saveFailed(error?.localizedDescription ?? "Unknown Photos error"))
                }
            }
        }
    }
}
