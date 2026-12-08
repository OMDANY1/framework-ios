import Foundation

/// Immutable in-memory/temp capture payload passed from CameraView into FilmPickerView.
struct CapturedShot: Identifiable, Equatable {
    let id: UUID
    let capturedAt: Date
    let aspectRatio: AspectRatioOption
    let settings: CameraSettings
    /// Processed HEIC/JPEG capture data.
    let processedData: Data
    /// Optional Bayer RAW / Apple ProRAW `.dng` temporary file URL for CIRAWFilter development.
    let rawTempURL: URL?
    /// Optional Simulator bundled asset name.
    let simulatorAssetName: String?

    var isRAW: Bool {
        rawTempURL != nil || settings.isRAWEnabled
    }

    static func == (lhs: CapturedShot, rhs: CapturedShot) -> Bool {
        lhs.id == rhs.id
    }
}
