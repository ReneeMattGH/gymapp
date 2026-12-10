import XCTest
@testable import Forma

final class TaxonomyTests: XCTestCase {
    func testEveryMuscleHasAPresentationGroup() {
        for muscle in Muscle.allCases {
            XCTAssertFalse(muscle.group.label.isEmpty, "\(muscle.rawValue) has no group label")
        }
        XCTAssertEqual(
            Set(Muscle.allCases.map(\.group)),
            Set(MuscleGroup.allCases),
            "Every presentation group must be reachable from the fine taxonomy"
        )
    }

    func testNonAnatomicalMusclesAreTheDeliveryCategories() {
        let nonAnatomical = Set(Muscle.allCases.filter { !$0.isAnatomical })
        XCTAssertEqual(nonAnatomical, [.fullBody, .cardiovascular, .mobility])
    }

    func testLegacyCoarseMusclesDecodeIntoFineMuscles() throws {
        let json = """
        {
          "id": "legacy-squat",
          "name": "Legacy Squat",
          "category": "strength",
          "primaryMuscles": ["quads", "glutes"],
          "secondaryMuscles": ["core"],
          "equipment": ["bodyweight"],
          "difficulty": "intermediate",
          "instructions": ["Sit down.", "Stand up."]
        }
        """
        let exercise = try JSONDecoder().decode(Exercise.self, from: Data(json.utf8))
        XCTAssertEqual(exercise.primaryMuscles, [.quadriceps, .glutes])
        XCTAssertEqual(exercise.secondaryMuscles, [.rectusAbdominis])
        XCTAssertEqual(exercise.experienceLevel, .intermediate, "Experience falls back to difficulty")
        XCTAssertEqual(exercise.executionSteps, exercise.instructions, "Execution steps fall back to instructions")
        XCTAssertTrue(exercise.isActive)
        XCTAssertEqual(exercise.setupInstructions, [])
    }

    func testCatalogIsInternallyConsistent() {
        let catalog = ExerciseCatalog.all
        XCTAssertGreaterThan(catalog.count, 0)
        XCTAssertEqual(Set(catalog.map(\.id)).count, catalog.count, "Exercise IDs must be unique")

        let ids = Set(catalog.map(\.id))
        for exercise in catalog {
            XCTAssertFalse(exercise.primaryMuscles.isEmpty, "\(exercise.id) has no primary muscle")
            XCTAssertFalse(exercise.supportedGoals.isEmpty, "\(exercise.id) declares no supported goals")
            XCTAssertNotNil(exercise.movementPattern, "\(exercise.id) has no movement pattern")
            if exercise.category != .mobility {
                XCTAssertNotNil(exercise.compoundClass, "\(exercise.id) has no compound/isolation class")
            }
            XCTAssertNotNil(exercise.source, "\(exercise.id) must declare provenance")
            XCTAssertTrue(exercise.isActive, "Bundled catalog should only ship active exercises")
            for alternative in exercise.alternatives {
                XCTAssertTrue(ids.contains(alternative), "\(exercise.id) points at missing alternative \(alternative)")
            }
            for reference in exercise.sourceReferences {
                XCTAssertFalse(reference.title.isEmpty)
            }
        }
    }

    func testCatalogUsesFineMusclesBeyondTheCoarseGroups() {
        let fineMuscles = Set(ExerciseCatalog.all.flatMap(\.primaryMuscles))
        XCTAssertTrue(fineMuscles.contains(.upperChest))
        XCTAssertTrue(fineMuscles.contains(.lats))
        XCTAssertTrue(fineMuscles.contains(.rearDeltoids))
        XCTAssertTrue(fineMuscles.contains(.quadriceps))
        XCTAssertTrue(fineMuscles.contains(.rectusAbdominis))
        XCTAssertFalse(
            fineMuscles.contains(.cardiovascular) && fineMuscles.contains(.mobility),
            "Conditioning and mobility must not be conflated"
        )
    }

    func testSearchStillMatchesTheCoarseGroupName() {
        let page = ExerciseService.search(
            ExerciseCatalog.all,
            filters: ExerciseFilters(query: "chest")
        )
        XCTAssertFalse(page.items.isEmpty, "Searching a coarse group must still find fine-taxonomy exercises")
        XCTAssertTrue(page.items.allSatisfy { exercise in
            exercise.primaryMuscles.contains { $0.group == .chest }
                || exercise.secondaryMuscles.contains { $0.group == .chest }
                || exercise.name.localizedCaseInsensitiveContains("chest")
        })
    }

    func testGeneratedPlanDeclaresAlgorithmVersionAndStatus() async throws {
        let profile = Profile(
            id: "test-user",
            name: "Test",
            age: 30,
            experience: .beginner,
            environment: .both,
            goals: [.general],
            limitations: nil,
            onboardingCompleted: true,
            createdAt: StoredTimestamp.now()
        )
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        let plan = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        XCTAssertEqual(plan.effectiveAlgorithmVersion, PlanGenerator.algorithmVersion)
        XCTAssertEqual(plan.planStatus, .active)
        XCTAssertNotNil(plan.generatedAt)
        XCTAssertEqual(plan.generatedAt, plan.createdAt)
    }

    func testBeginnerPlansNeverPrescribeAdvancedExercises() throws {
        let profile = Profile(
            id: "test-user",
            name: "Test",
            age: 30,
            experience: .beginner,
            environment: .both,
            goals: [.strength],
            limitations: nil,
            onboardingCompleted: true,
            createdAt: StoredTimestamp.now()
        )
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 2, 4, 6], sessionMinutes: 60)
        let plan = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        let catalog = ExerciseCatalog.byID
        for day in plan.trainingDays {
            for item in day.exercises {
                let exercise = try XCTUnwrap(catalog[item.exerciseId])
                XCTAssertNotEqual(exercise.experienceLevel, .advanced)
                XCTAssertNotEqual(exercise.experienceLevel, .intermediate)
            }
        }
    }
}
