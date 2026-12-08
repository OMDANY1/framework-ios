import AVFoundation
import Combine
import Photos
import UIKit

/// Normalized authorization state shared by Camera and Photo Library permission checks.
enum PermissionState: Equatable {
    case notDetermined
    case authorized
    case limited
    case denied
    case restricted

    var isGranted: Bool {
        self == .authorized || self == .limited
    }

    var needsFallbackScreen: Bool {
        self == .denied || self == .restricted
    }

    var needsUserPrompt: Bool {
        self == .notDetermined
    }

    static func from(avStatus: AVAuthorizationStatus) -> PermissionState {
        switch avStatus {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .denied
        }
    }

    static func from(phStatus: PHAuthorizationStatus) -> PermissionState {
        switch phStatus {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .limited: return .limited
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .denied
        }
    }
}

enum PermissionKind: Equatable {
    case camera
    case photoLibraryAdd

    var title: String {
        switch self {
        case .camera:
            return "Camera Access Required"
        case .photoLibraryAdd:
            return "Photos Access Required"
        }
    }

    var message: String {
        switch self {
        case .camera:
            return "FRAMEWORK needs access to your camera to show the live viewfinder, dial manual exposure and focus, and capture RAW film frames."
        case .photoLibraryAdd:
            return "FRAMEWORK needs permission to add photographs to your Camera Roll so your developed prints can be saved."
        }
    }

    var symbolName: String {
        switch self {
        case .camera: return "camera.aperture"
        case .photoLibraryAdd: return "photo.on.rectangle"
        }
    }
}

/// Manages Camera and Photo Library authorization states gracefully with Settings deep-link recovery.
@MainActor
final class PermissionsManager: ObservableObject {
    @Published private(set) var cameraState: PermissionState = .notDetermined
    @Published private(set) var photoAddState: PermissionState = .notDetermined

    init() {
        refresh()
    }

    func refresh() {
        #if targetEnvironment(simulator)
        cameraState = .authorized
        #else
        cameraState = PermissionState.from(avStatus: AVCaptureDevice.authorizationStatus(for: .video))
        #endif
        photoAddState = PermissionState.from(phStatus: PHPhotoLibrary.authorizationStatus(for: .addOnly))
    }

    @discardableResult
    func requestCameraAccess() async -> PermissionState {
        #if targetEnvironment(simulator)
        cameraState = .authorized
        return .authorized
        #else
        let current = PermissionState.from(avStatus: AVCaptureDevice.authorizationStatus(for: .video))
        if current != .notDetermined {
            cameraState = current
            return current
        }
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        let updated: PermissionState = granted ? .authorized : .denied
        cameraState = updated
        return updated
        #endif
    }

    @discardableResult
    func requestPhotoAddAccess() async -> PermissionState {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        let mapped = PermissionState.from(phStatus: status)
        photoAddState = mapped
        return mapped
    }

    func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString),
              UIApplication.shared.canOpenURL(url) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}
