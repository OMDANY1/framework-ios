import CoreGraphics
import Foundation

// MARK: - Pose Guide Domain Models (100% Original FRAMEWORK Assets)

enum PoseCategory: String, CaseIterable, Codable, Hashable, Identifiable {
    case her = "Her"
    case him = "Him"
    case couples = "Couples"
    case friends = "Friends"

    var id: String { rawValue }

    var isMultiPerson: Bool {
        self == .couples || self == .friends
    }
}

enum PoseTag: String, CaseIterable, Codable, Hashable, Identifiable {
    case standing = "Standing"
    case sitting = "Sitting"
    case walking = "Walking"
    case closeUps = "Close-ups"

    var id: String { rawValue }
}

/// The 19 standard Apple Vision human body-pose joints (`VNHumanBodyPoseObservation.JointName`).
enum PoseJointName: String, CaseIterable, Codable, Hashable {
    case nose
    case leftEye
    case rightEye
    case leftEar
    case rightEar
    case neck
    case leftShoulder
    case rightShoulder
    case leftElbow
    case rightElbow
    case leftWrist
    case rightWrist
    case root
    case leftHip
    case rightHip
    case leftKnee
    case rightKnee
    case leftAnkle
    case rightAnkle

    /// Core skeletal joints prioritized during pose matching (more stable than ears/eyes).
    static let coreMatchingJoints: [PoseJointName] = [
        .nose,
        .neck,
        .leftShoulder, .rightShoulder,
        .leftElbow, .rightElbow,
        .leftWrist, .rightWrist,
        .root,
        .leftHip, .rightHip,
        .leftKnee, .rightKnee,
        .leftAnkle, .rightAnkle
    ]
}

/// Normalized joint coordinate in top-left 0...1 frame space (x: left->right, y: top->bottom).
struct PosePoint: Codable, Equatable, Hashable {
    let x: Double
    let y: Double

    var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }

    var isWithinUnitBounds: Bool {
        x.isFinite && y.isFinite && x >= 0.0 && x <= 1.0 && y >= 0.0 && y <= 1.0
    }
}

/// A single Pose Guide template (built-in JSON or user-copied custom pose).
struct Pose: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let name: String
    let category: PoseCategory
    let tags: [PoseTag]
    let hint: String
    /// Primary figure's normalized joints (all 19 Vision joints for built-in poses, 0...1 space).
    let joints: [PoseJointName: PosePoint]
    /// Optional additional figure(s) for multi-person categories (Couples / Friends).
    let additionalFigures: [[PoseJointName: PosePoint]]?
    /// True for user-created poses captured via "Copy a Pose".
    var isCustom: Bool

    init(
        id: String,
        name: String,
        category: PoseCategory,
        tags: [PoseTag],
        hint: String,
        joints: [PoseJointName: PosePoint],
        additionalFigures: [[PoseJointName: PosePoint]]? = nil,
        isCustom: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.tags = tags
        self.hint = hint
        self.joints = joints
        self.additionalFigures = additionalFigures
        self.isCustom = isCustom
    }

    /// All human figures contained in this pose (1 for solo Her/Him, 2+ for Couples/Friends).
    var allFigures: [[PoseJointName: PosePoint]] {
        var list = [joints]
        if let extra = additionalFigures, !extra.isEmpty {
            list.append(contentsOf: extra)
        }
        return list
    }

    enum CodingKeys: String, CodingKey {
        case id, name, category, tags, hint, joints, additionalFigures, isCustom
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        category = try container.decode(PoseCategory.self, forKey: .category)
        tags = try container.decode([PoseTag].self, forKey: .tags)
        hint = try container.decode(String.self, forKey: .hint)

        let rawJoints = try container.decode([String: PosePoint].self, forKey: .joints)
        joints = Self.parseJointMap(rawJoints)

        if let rawAdditional = try container.decodeIfPresent([[String: PosePoint]].self, forKey: .additionalFigures) {
            additionalFigures = rawAdditional.map { Self.parseJointMap($0) }
        } else {
            additionalFigures = nil
        }

        isCustom = try container.decodeIfPresent(Bool.self, forKey: .isCustom) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(category, forKey: .category)
        try container.encode(tags, forKey: .tags)
        try container.encode(hint, forKey: .hint)
        try container.encode(Self.serializeJointMap(joints), forKey: .joints)
        if let additionalFigures {
            try container.encode(additionalFigures.map { Self.serializeJointMap($0) }, forKey: .additionalFigures)
        }
        try container.encode(isCustom, forKey: .isCustom)
    }

    private static func parseJointMap(_ raw: [String: PosePoint]) -> [PoseJointName: PosePoint] {
        var map: [PoseJointName: PosePoint] = [:]
        map.reserveCapacity(raw.count)
        for (key, value) in raw {
            if let joint = PoseJointName(rawValue: key) {
                map[joint] = value
            }
        }
        return map
    }

    private static func serializeJointMap(_ map: [PoseJointName: PosePoint]) -> [String: PosePoint] {
        var raw: [String: PosePoint] = [:]
        raw.reserveCapacity(map.count)
        for (key, value) in map {
            raw[key.rawValue] = value
        }
        return raw
    }
}

/// Top-level JSON container for bundled poses (`poses.json`).
struct PoseCatalogDocument: Codable {
    let version: Int
    let poses: [Pose]
}
