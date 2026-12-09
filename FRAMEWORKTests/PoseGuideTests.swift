import XCTest
@testable import FRAMEWORK

final class PoseGuideTests: XCTestCase {
    private let matcher = PoseMatcher()

    // MARK: - Pose JSON Loader Tests (24 Original Poses, 19 Vision Joints)

    func testBundledPosesJSONLoadsExactly24ValidOriginalPoses() throws {
        let poses = try PoseLibraryLoader.loadBundledPoses()
        XCTAssertEqual(poses.count, 24, "Expected exactly 24 hand-crafted poses in poses.json")

        let uniqueIDs = Set(poses.map(\.id))
        XCTAssertEqual(uniqueIDs.count, 24, "All pose IDs must be unique")

        let categories = Set(poses.map(\.category))
        XCTAssertEqual(categories, Set(PoseCategory.allCases), "All 4 categories (Her/Him/Couples/Friends) must be present")

        let tags = Set(poses.flatMap(\.tags))
        XCTAssertEqual(tags, Set(PoseTag.allCases), "All 4 tags (Standing/Sitting/Walking/Close-ups) must be present")

        for pose in poses {
            XCTAssertFalse(pose.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(pose.hint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(pose.tags.isEmpty)
            XCTAssertFalse(pose.isCustom)

            XCTAssertEqual(
                Set(pose.joints.keys),
                Set(PoseJointName.allCases),
                "Pose \(pose.id) must define all 19 Vision body-pose joints"
            )
            for (joint, pt) in pose.joints {
                XCTAssertTrue(
                    pt.isWithinUnitBounds,
                    "Joint \(joint.rawValue) in \(pose.id) out of 0...1 bounds: (\(pt.x), \(pt.y))"
                )
            }

            if pose.category.isMultiPerson {
                XCTAssertGreaterThanOrEqual(
                    pose.allFigures.count,
                    2,
                    "Multi-person pose \(pose.id) must contain at least 2 figures"
                )
                for extraFigure in pose.additionalFigures ?? [] {
                    XCTAssertEqual(Set(extraFigure.keys), Set(PoseJointName.allCases))
                    for (_, pt) in extraFigure {
                        XCTAssertTrue(pt.isWithinUnitBounds)
                    }
                }
            }
        }
    }

    func testDecoderRejectsMalformedPoseJSON() {
        let invalidData = Data("{\"version\":1,\"poses\":[{\"id\":\"broken\"}]}".utf8)
        XCTAssertThrowsError(try PoseLibraryLoader.decodePoses(from: invalidData))
    }

    // MARK: - Pure PoseMatcher Unit Tests (Single Person)

    func testExactPoseMatchReturnsZeroDistanceAndMatchedTrue() throws {
        let pose = try XCTUnwrap(PoseLibraryLoader.loadBundledPoses().first { !$0.category.isMultiPerson })
        let detected = makeDetectedPerson(from: pose.joints)

        let result = matcher.match(detectedPeople: [detected], targetPose: pose)
        XCTAssertTrue(result.isMatched)
        XCTAssertLessThan(result.averageDistance, 0.001)
        XCTAssertEqual(result.matchedFigureCount, 1)
        XCTAssertGreaterThan(result.score, 0.99)
    }

    func testPoseMatchIsInvariantToTranslationAndScale() throws {
        let pose = try XCTUnwrap(PoseLibraryLoader.loadBundledPoses().first { $0.id == "her-sunlit-turn" })

        // Shrink to 0.52x around (0.5, 0.5) and translate by (+0.18, -0.09)
        let transformed = makeDetectedPerson(
            from: pose.joints,
            scale: 0.52,
            offsetX: 0.18,
            offsetY: -0.09
        )

        let result = matcher.match(detectedPeople: [transformed], targetPose: pose)
        XCTAssertTrue(result.isMatched, "Shifted & scaled identical pose should still match")
        XCTAssertLessThan(result.averageDistance, 0.001)
    }

    func testDistinctPoseDoesNotMatchWithinTolerance() throws {
        let poses = try PoseLibraryLoader.loadBundledPoses()
        let standingPose = try XCTUnwrap(poses.first { $0.id == "him-pocket-stance" })
        let sittingPose = try XCTUnwrap(poses.first { $0.id == "her-step-perch" })

        let detectedSitting = makeDetectedPerson(from: sittingPose.joints)
        let result = matcher.match(detectedPeople: [detectedSitting], targetPose: standingPose)

        XCTAssertFalse(result.isMatched, "Sitting pose should not match a standing target pose")
        XCTAssertGreaterThan(result.averageDistance, matcher.tolerance)
    }

    func testInsufficientConfidentJointsDoesNotMatch() throws {
        let pose = try XCTUnwrap(PoseLibraryLoader.loadBundledPoses().first)
        // Only 3 high-confidence joints (below the 5-joint minimum)
        var sparse: [PoseJointName: DetectedPoseJoint] = [:]
        for joint in [PoseJointName.nose, .neck, .leftShoulder] {
            if let pt = pose.joints[joint] {
                sparse[joint] = DetectedPoseJoint(point: pt, confidence: 0.95)
            }
        }
        for joint in [PoseJointName.rightShoulder, .leftHip, .rightHip, .leftKnee] {
            if let pt = pose.joints[joint] {
                sparse[joint] = DetectedPoseJoint(point: pt, confidence: 0.10) // below threshold
            }
        }

        let result = matcher.match(detectedPeople: [DetectedPersonPose(joints: sparse)], targetPose: pose)
        XCTAssertFalse(result.isMatched)
        XCTAssertEqual(result.averageDistance, .infinity)
    }

    // MARK: - Pure PoseMatcher Unit Tests (Multi-Person Couples / Friends)

    func testMultiPersonPoseMatchesRegardlessOfDetectionOrder() throws {
        let couplePose = try XCTUnwrap(PoseLibraryLoader.loadBundledPoses().first { $0.id == "couples-shoulder-lean" })
        XCTAssertEqual(couplePose.allFigures.count, 2)

        // Provide detections in reversed order (partner first, primary second) with slight shift/scale
        let personB = makeDetectedPerson(from: couplePose.allFigures[1], scale: 0.78, offsetX: 0.05, offsetY: 0.02)
        let personA = makeDetectedPerson(from: couplePose.allFigures[0], scale: 0.82, offsetX: -0.04, offsetY: 0.01)

        let result = matcher.match(detectedPeople: [personB, personA], targetPose: couplePose)
        XCTAssertTrue(result.isMatched)
        XCTAssertEqual(result.matchedFigureCount, 2)
        XCTAssertEqual(result.requiredFigureCount, 2)
        XCTAssertLessThan(result.averageDistance, 0.001)
    }

    func testMultiPersonPoseFailsCleanlyWhenOnlyOnePersonDetected() throws {
        let friendsPose = try XCTUnwrap(PoseLibraryLoader.loadBundledPoses().first { $0.id == "friends-easy-lean" })
        let singlePerson = makeDetectedPerson(from: friendsPose.allFigures[0])

        let result = matcher.match(detectedPeople: [singlePerson], targetPose: friendsPose)
        XCTAssertFalse(result.isMatched)
        XCTAssertEqual(result.matchedFigureCount, 1)
        XCTAssertEqual(result.requiredFigureCount, 2)
        XCTAssertEqual(result.statusHint, "Need 2 people in frame")
    }

    // MARK: - Test Helpers

    private func makeDetectedPerson(
        from joints: [PoseJointName: PosePoint],
        scale: Double = 1.0,
        offsetX: Double = 0.0,
        offsetY: Double = 0.0,
        confidence: Float = 0.95
    ) -> DetectedPersonPose {
        var map: [PoseJointName: DetectedPoseJoint] = [:]
        for (joint, pt) in joints {
            let nx = 0.5 + (pt.x - 0.5) * scale + offsetX
            let ny = 0.5 + (pt.y - 0.5) * scale + offsetY
            map[joint] = DetectedPoseJoint(
                point: PosePoint(x: min(max(nx, 0.0), 1.0), y: min(max(ny, 0.0), 1.0)),
                confidence: confidence
            )
        }
        return DetectedPersonPose(joints: map)
    }
}
