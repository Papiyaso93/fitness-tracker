import Foundation
import SwiftData

/// Un exercice planifié dans une séance de musculation du nouveau constructeur — distinct
/// d'`ExercisePlan` (lié au Cycle 1 existant), pour ne pas recoupler les deux systèmes.
@Model
final class PlannedExercise {
    var id: UUID
    var muscleGroup: String
    var exerciseName: String
    var technique: SetTechnique
    var resistanceMode: ResistanceMode
    var targetSets: Int
    var targetWeight: Double?
    var isRepsRange: Bool
    var targetRepsMin: Int
    var targetRepsMax: Int
    var order: Int
    /// Partagé par les exercices d'un superset, ou les paliers d'un dropset (une entrée par palier).
    var groupId: UUID?

    var session: CycleSession?

    init(
        muscleGroup: String,
        exerciseName: String,
        technique: SetTechnique = .normal,
        resistanceMode: ResistanceMode,
        targetSets: Int,
        targetWeight: Double? = nil,
        isRepsRange: Bool,
        targetRepsMin: Int,
        targetRepsMax: Int,
        order: Int = 0,
        groupId: UUID? = nil
    ) {
        self.id = UUID()
        self.muscleGroup = muscleGroup
        self.exerciseName = exerciseName
        self.technique = technique
        self.resistanceMode = resistanceMode
        self.targetSets = targetSets
        self.targetWeight = targetWeight
        self.isRepsRange = isRepsRange
        self.targetRepsMin = targetRepsMin
        self.targetRepsMax = targetRepsMax
        self.order = order
        self.groupId = groupId
    }

    var repsLabel: String {
        isRepsRange ? "\(targetRepsMin)-\(targetRepsMax)" : "\(targetRepsMin)"
    }
}
