import CoreGraphics
import Foundation

/// Capture and crop aspect ratios supported by FRAMEWORK.
enum AspectRatioOption: String, CaseIterable, Codable, Hashable, Identifiable {
    case threeFour = "3:4"
    case fourFive = "4:5"
    case square = "1:1"
    case nineSixteen = "9:16"

    var id: String { rawValue }
    var label: String { rawValue }

    /// Portrait Width / Height ratio.
    var ratio: CGFloat {
        switch self {
        case .threeFour: return 3.0 / 4.0
        case .fourFive: return 4.0 / 5.0
        case .square: return 1.0
        case .nineSixteen: return 9.0 / 16.0
        }
    }

    func cropRect(in extent: CGRect) -> CGRect {
        guard extent.width > 0, extent.height > 0 else { return extent }
        let sourceRatio = extent.width / extent.height
        let targetRatio = ratio
        if abs(sourceRatio - targetRatio) < 0.002 {
            return extent
        }
        if sourceRatio > targetRatio {
            let newW = extent.height * targetRatio
            let dx = (extent.width - newW) * 0.5
            return CGRect(x: extent.minX + dx, y: extent.minY, width: newW, height: extent.height).integral
        } else {
            let newH = extent.width / targetRatio
            let dy = (extent.height - newH) * 0.5
            return CGRect(x: extent.minX, y: extent.minY + dy, width: extent.width, height: newH).integral
        }
    }
}
