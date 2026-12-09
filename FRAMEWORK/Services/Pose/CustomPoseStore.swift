import Combine
import Foundation

#if canImport(SwiftData)
import SwiftData
#endif

// MARK: - Persistence Protocol

@MainActor
private protocol CustomPosePersistence {
    func fetchAll() -> [Pose]
    func save(_ pose: Pose) throws
    func delete(id: String) throws
}

// MARK: - SwiftData Backend (iOS 17+)

#if canImport(SwiftData)
@available(iOS 17.0, *)
@Model
final class CustomPoseEntity {
    var poseId: String
    var name: String
    var categoryRaw: String
    var tagsJSON: Data
    var hint: String
    var jointsJSON: Data
    var additionalFiguresJSON: Data?
    var createdAt: Date

    init(
        poseId: String,
        name: String,
        categoryRaw: String,
        tagsJSON: Data,
        hint: String,
        jointsJSON: Data,
        additionalFiguresJSON: Data?,
        createdAt: Date = Date()
    ) {
        self.poseId = poseId
        self.name = name
        self.categoryRaw = categoryRaw
        self.tagsJSON = tagsJSON
        self.hint = hint
        self.jointsJSON = jointsJSON
        self.additionalFiguresJSON = additionalFiguresJSON
        self.createdAt = createdAt
    }

    func toPose() -> Pose? {
        guard let category = PoseCategory(rawValue: categoryRaw),
              let tags = try? JSONDecoder().decode([PoseTag].self, from: tagsJSON),
              let rawJoints = try? JSONDecoder().decode([String: PosePoint].self, from: jointsJSON) else {
            return nil
        }

        var jointMap: [PoseJointName: PosePoint] = [:]
        for (k, v) in rawJoints {
            if let name = PoseJointName(rawValue: k) {
                jointMap[name] = v
            }
        }
        guard !jointMap.isEmpty else { return nil }

        var extraFigures: [[PoseJointName: PosePoint]]?
        if let additionalFiguresJSON,
           let rawList = try? JSONDecoder().decode([[String: PosePoint]].self, from: additionalFiguresJSON) {
            let parsed = rawList.map { dict -> [PoseJointName: PosePoint] in
                var m: [PoseJointName: PosePoint] = [:]
                for (k, v) in dict {
                    if let name = PoseJointName(rawValue: k) {
                        m[name] = v
                    }
                }
                return m
            }.filter { !$0.isEmpty }
            if !parsed.isEmpty {
                extraFigures = parsed
            }
        }

        return Pose(
            id: poseId,
            name: name,
            category: category,
            tags: tags.isEmpty ? [.standing] : tags,
            hint: hint,
            joints: jointMap,
            additionalFigures: extraFigures,
            isCustom: true
        )
    }

    static func from(pose: Pose) throws -> CustomPoseEntity {
        let encoder = JSONEncoder()
        let tagsData = try encoder.encode(pose.tags)

        var rawJoints: [String: PosePoint] = [:]
        for (k, v) in pose.joints {
            rawJoints[k.rawValue] = v
        }
        let jointsData = try encoder.encode(rawJoints)

        var extraData: Data?
        if let extras = pose.additionalFigures, !extras.isEmpty {
            let rawExtras = extras.map { map -> [String: PosePoint] in
                var raw: [String: PosePoint] = [:]
                for (k, v) in map {
                    raw[k.rawValue] = v
                }
                return raw
            }
            extraData = try encoder.encode(rawExtras)
        }

        return CustomPoseEntity(
            poseId: pose.id,
            name: pose.name,
            categoryRaw: pose.category.rawValue,
            tagsJSON: tagsData,
            hint: pose.hint,
            jointsJSON: jointsData,
            additionalFiguresJSON: extraData
        )
    }
}

@available(iOS 17.0, *)
@MainActor
private final class SwiftDataCustomPosePersistence: CustomPosePersistence {
    private let container: ModelContainer

    init() throws {
        self.container = try ModelContainer(for: CustomPoseEntity.self)
    }

    func fetchAll() -> [Pose] {
        let descriptor = FetchDescriptor<CustomPoseEntity>(
            sortBy: [SortDescriptor(\CustomPoseEntity.createdAt, order: .reverse)]
        )
        guard let records = try? container.mainContext.fetch(descriptor) else {
            return []
        }
        return records.compactMap { $0.toPose() }
    }

    func save(_ pose: Pose) throws {
        let entity = try CustomPoseEntity.from(pose: pose)
        container.mainContext.insert(entity)
        try container.mainContext.save()
    }

    func delete(id: String) throws {
        let descriptor = FetchDescriptor<CustomPoseEntity>()
        let records = try container.mainContext.fetch(descriptor)
        for record in records where record.poseId == id {
            container.mainContext.delete(record)
        }
        try container.mainContext.save()
    }
}
#endif

// MARK: - iOS 16 JSON Fallback Backend

@MainActor
private final class JSONFallbackCustomPosePersistence: CustomPosePersistence {
    private let fileURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = appSupport.appendingPathComponent("FRAMEWORK", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.fileURL = folder.appendingPathComponent("custom_poses.json")
    }

    func fetchAll() -> [Pose] {
        guard let data = try? Data(contentsOf: fileURL),
              let poses = try? JSONDecoder().decode([Pose].self, from: data) else {
            return []
        }
        return poses.map { p in
            var copy = p
            copy.isCustom = true
            return copy
        }
    }

    func save(_ pose: Pose) throws {
        var existing = fetchAll().filter { $0.id != pose.id }
        var custom = pose
        custom.isCustom = true
        existing.insert(custom, at: 0)
        let data = try JSONEncoder().encode(existing)
        try data.write(to: fileURL, options: .atomic)
    }

    func delete(id: String) throws {
        let remaining = fetchAll().filter { $0.id != id }
        let data = try JSONEncoder().encode(remaining)
        try data.write(to: fileURL, options: .atomic)
    }
}

// MARK: - Observable Store Shared Across Pose Library & Camera

/// Persists user-created "Copy a Pose" entries using SwiftData on iOS 17+ and a transparent
/// Application Support JSON store fallback on iOS 16.
@MainActor
final class CustomPoseStore: ObservableObject {
    @Published private(set) var customPoses: [Pose] = []
    @Published private(set) var builtInPoses: [Pose] = []
    @Published var lastError: String?

    private var persistence: CustomPosePersistence?
    private var hasLoaded = false

    var allPoses: [Pose] {
        customPoses + builtInPoses
    }

    var isUsingSwiftData: Bool {
        #if canImport(SwiftData)
        if #available(iOS 17.0, *) {
            return persistence is SwiftDataCustomPosePersistence
        }
        #endif
        return false
    }

    func loadIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true

        if let loaded = try? PoseLibraryLoader.loadBundledPoses() {
            builtInPoses = loaded
        }

        let backend = makePersistence()
        persistence = backend
        customPoses = backend.fetchAll()
    }

    @discardableResult
    func saveCustomPose(
        name: String,
        category: PoseCategory,
        tags: [PoseTag],
        hint: String,
        extracted: ExtractedPhotoPose
    ) -> Pose? {
        loadIfNeeded()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? "Custom Pose" : trimmedName
        let trimmedHint = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalHint = trimmedHint.isEmpty ? "Match the custom silhouette from your photo." : trimmedHint
        let finalTags = tags.isEmpty ? [.standing] : tags

        let pose = Pose(
            id: "custom-\(UUID().uuidString.lowercased())",
            name: finalName,
            category: category,
            tags: finalTags,
            hint: finalHint,
            joints: extracted.primaryJoints,
            additionalFigures: extracted.additionalFigures.isEmpty ? nil : extracted.additionalFigures,
            isCustom: true
        )

        do {
            try persistence?.save(pose)
            customPoses = persistence?.fetchAll() ?? ([pose] + customPoses)
            lastError = nil
            return pose
        } catch {
            lastError = "Could not save custom pose."
            return nil
        }
    }

    func deleteCustomPose(id: String) {
        loadIfNeeded()
        do {
            try persistence?.delete(id: id)
            customPoses = persistence?.fetchAll() ?? customPoses.filter { $0.id != id }
            lastError = nil
        } catch {
            lastError = "Could not delete custom pose."
        }
    }

    private func makePersistence() -> CustomPosePersistence {
        #if canImport(SwiftData)
        if #available(iOS 17.0, *) {
            if let swiftDataStore = try? SwiftDataCustomPosePersistence() {
                return swiftDataStore
            }
        }
        #endif
        return JSONFallbackCustomPosePersistence()
    }
}
