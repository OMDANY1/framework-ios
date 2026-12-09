import Foundation

/// Loads bundled built-in poses from `poses.json`. Pure & unit-testable.
enum PoseLibraryLoader {
    enum LoaderError: Error, LocalizedError {
        case missingBundleResource
        case decodingFailed(Error)

        var errorDescription: String? {
            switch self {
            case .missingBundleResource:
                return "Could not locate poses.json in the app bundle."
            case .decodingFailed(let err):
                return "Failed to decode poses.json: \(err.localizedDescription)"
            }
        }
    }

    /// Loads and decodes all built-in poses from the provided bundle (defaults to the bundle containing FRAMEWORK).
    static func loadBundledPoses(from bundle: Bundle = defaultBundle) throws -> [Pose] {
        guard let url = bundle.url(forResource: "poses", withExtension: "json") else {
            throw LoaderError.missingBundleResource
        }
        let data = try Data(contentsOf: url)
        return try decodePoses(from: data)
    }

    /// Pure decoding entry point for unit testing from raw JSON data.
    static func decodePoses(from data: Data) throws -> [Pose] {
        do {
            let document = try JSONDecoder().decode(PoseCatalogDocument.self, from: data)
            return document.poses
        } catch {
            throw LoaderError.decodingFailed(error)
        }
    }

    private final class BundleToken {}

    static var defaultBundle: Bundle {
        let tokenBundle = Bundle(for: BundleToken.self)
        if tokenBundle.url(forResource: "poses", withExtension: "json") != nil {
            return tokenBundle
        }
        return Bundle.main
    }
}
