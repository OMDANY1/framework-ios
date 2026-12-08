import Foundation

enum FlashOption: String, CaseIterable, Codable, Hashable, Identifiable {
    case off = "OFF"
    case auto = "AUTO"
    case on = "ON"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .off: return "bolt.slash"
        case .auto: return "bolt.badge.a"
        case .on: return "bolt.fill"
        }
    }

    var next: FlashOption {
        switch self {
        case .off: return .auto
        case .auto: return .on
        case .on: return .off
        }
    }
}

/// Live manual exposure & focus parameters and captured sensor EXIF values rendered in SF Mono.
struct CameraSettings: Codable, Equatable, Hashable {
    var iso: Double = 400
    var shutterSpeedSeconds: Double = 1.0 / 125.0
    var fStop: Double = 1.8
    var exposureBias: Double = 0.0
    var focalLengthMM: Int = 28
    var lensName: String = "28mm f/1.8"
    var flash: FlashOption = .off
    var isRAWEnabled: Bool = true
    var isAutoISO: Bool = true
    var isAutoShutter: Bool = true
    var isAutoFocus: Bool = true
    /// Normalized AVCaptureDevice lensPosition in [0.0 (near) ... 1.0 (far / infinity)].
    var lensPosition: Double = 0.5

    static let `default` = CameraSettings()

    static func clampedLensPosition(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }

    var formattedISO: String {
        "ISO \(Int(round(iso)))"
    }

    var formattedShutter: String {
        if shutterSpeedSeconds >= 1.0 {
            return String(format: "%.1fs", shutterSpeedSeconds)
        }
        let denom = max(1, Int(round(1.0 / max(shutterSpeedSeconds, 0.0001))))
        return "1/\(denom)"
    }

    var formattedAperture: String {
        String(format: "f/%.1f", fStop)
    }

    var formattedEV: String {
        if abs(exposureBias) < 0.05 { return "0.0 EV" }
        return String(format: "%+.1f EV", exposureBias)
    }

    var formattedFocus: String {
        if isAutoFocus {
            return "AF"
        }
        let clamped = Self.clampedLensPosition(lensPosition)
        if clamped <= 0.03 { return "MF NEAR" }
        if clamped >= 0.97 { return "MF ∞" }
        return String(format: "MF %.2f", clamped)
    }

    var hasManualOverrides: Bool {
        !isAutoISO || !isAutoShutter || !isAutoFocus || abs(exposureBias) >= 0.05
    }

    var telemetrySummary: String {
        "\(formattedISO) · \(formattedShutter)s · \(formattedAperture) · \(formattedEV)"
    }
}

/// Classic discrete analog camera shutter speed detents.
struct ShutterDetent: Identifiable, Hashable {
    let id: Double
    let seconds: Double
    let label: String

    static let stops: [ShutterDetent] = [
        ShutterDetent(id: 1.0 / 4000.0, seconds: 1.0 / 4000.0, label: "1/4000"),
        ShutterDetent(id: 1.0 / 2000.0, seconds: 1.0 / 2000.0, label: "1/2000"),
        ShutterDetent(id: 1.0 / 1000.0, seconds: 1.0 / 1000.0, label: "1/1000"),
        ShutterDetent(id: 1.0 / 500.0, seconds: 1.0 / 500.0, label: "1/500"),
        ShutterDetent(id: 1.0 / 250.0, seconds: 1.0 / 250.0, label: "1/250"),
        ShutterDetent(id: 1.0 / 125.0, seconds: 1.0 / 125.0, label: "1/125"),
        ShutterDetent(id: 1.0 / 60.0, seconds: 1.0 / 60.0, label: "1/60"),
        ShutterDetent(id: 1.0 / 30.0, seconds: 1.0 / 30.0, label: "1/30"),
        ShutterDetent(id: 1.0 / 15.0, seconds: 1.0 / 15.0, label: "1/15"),
        ShutterDetent(id: 1.0 / 8.0, seconds: 1.0 / 8.0, label: "1/8"),
        ShutterDetent(id: 1.0 / 4.0, seconds: 1.0 / 4.0, label: "1/4")
    ]
}
