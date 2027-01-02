import Foundation
import SwiftData

/// DTOs de l'export "Bilan coach" — miroir Codable des modèles SwiftData, en listes plates
/// reliées par id plutôt qu'en hiérarchie imbriquée, pour rester simple à construire depuis des
/// FetchDescriptor indépendants. Tout l'historique est exporté, sans filtre de date.
struct BilanExportPayload: Codable {
    var exportedAt: Date
    var programs: [ProgramDTO]
    var cycles: [CycleDTO]
    var cycleSessions: [CycleSessionDTO]
    /// Séries loguées hors de toute séance planifiée (ex: import d'historique externe) — sans ça,
    /// cet export ne serait pas une sauvegarde complète.
    var orphanSetEntries: [SetEntryDTO]
    var meals: [MealDTO]
    var transitLogs: [TransitDTO]
    var sleepLogs: [SleepDTO]
    var metricEntries: [MetricDTO]
    var bodyMeasurements: [BodyMeasurementDTO]
    var weeklyCheckIns: [WeeklyCheckInDTO]

    init(
        exportedAt: Date,
        programs: [ProgramDTO],
        cycles: [CycleDTO],
        cycleSessions: [CycleSessionDTO],
        orphanSetEntries: [SetEntryDTO],
        meals: [MealDTO],
        transitLogs: [TransitDTO],
        sleepLogs: [SleepDTO],
        metricEntries: [MetricDTO],
        bodyMeasurements: [BodyMeasurementDTO],
        weeklyCheckIns: [WeeklyCheckInDTO]
    ) {
        self.exportedAt = exportedAt
        self.programs = programs
        self.cycles = cycles
        self.cycleSessions = cycleSessions
        self.orphanSetEntries = orphanSetEntries
        self.meals = meals
        self.transitLogs = transitLogs
        self.sleepLogs = sleepLogs
        self.metricEntries = metricEntries
        self.bodyMeasurements = bodyMeasurements
        self.weeklyCheckIns = weeklyCheckIns
    }

    /// Décodage manuel : `bodyMeasurements`/`weeklyCheckIns` sont absents des exports plus anciens
    /// (ajoutés après coup) — sans ce fallback, réimporter une sauvegarde ou un programme généré
    /// avant cet ajout échouerait entièrement plutôt que de simplement ignorer ces deux listes.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exportedAt = try container.decode(Date.self, forKey: .exportedAt)
        programs = try container.decode([ProgramDTO].self, forKey: .programs)
        cycles = try container.decode([CycleDTO].self, forKey: .cycles)
        cycleSessions = try container.decode([CycleSessionDTO].self, forKey: .cycleSessions)
        orphanSetEntries = try container.decode([SetEntryDTO].self, forKey: .orphanSetEntries)
        meals = try container.decode([MealDTO].self, forKey: .meals)
        transitLogs = try container.decode([TransitDTO].self, forKey: .transitLogs)
        sleepLogs = try container.decode([SleepDTO].self, forKey: .sleepLogs)
        metricEntries = try container.decode([MetricDTO].self, forKey: .metricEntries)
        bodyMeasurements = try container.decodeIfPresent([BodyMeasurementDTO].self, forKey: .bodyMeasurements) ?? []
        weeklyCheckIns = try container.decodeIfPresent([WeeklyCheckInDTO].self, forKey: .weeklyCheckIns) ?? []
    }
}

struct ObjectiveDTO: Codable {
    var category: String
    var isMeasurable: Bool
    var freeText: String?
    var metricType: String?
    var customMetricName: String?
    var customUnit: String?
    var mode: String?
    var startValue: Double?
    var targetValue: Double?
    var summary: String
    var outcome: String?
    var outcomeDate: Date?
}

struct ProgramDTO: Codable {
    var id: UUID
    var title: String
    var programDescription: String?
    var startDate: Date?
    var endDate: Date?
    var status: String
    var principalObjectives: [ObjectiveDTO]
    var secondaryObjectives: [ObjectiveDTO]
}

struct CycleDTO: Codable {
    var id: UUID
    var programId: UUID?
    var name: String
    var startDate: Date
    var endDate: Date
    var type: String
    var isActive: Bool
    var status: String
    var notes: String?
    var isProgramPlan: Bool?
    var objectifsPrincipaux: [String]
    var objectifsSecondaires: [String]
    var objectives: [ObjectiveDTO]
}

struct PlannedExerciseDTO: Codable, Equatable {
    var muscleGroup: String
    var exerciseName: String
    var technique: String
    var resistanceMode: String
    var targetSets: Int
    var targetWeight: Double?
    var isRepsRange: Bool
    var targetRepsMin: Int
    var targetRepsMax: Int
    var groupId: UUID?
}

struct SetEntryDTO: Codable {
    var date: Date
    var exerciseName: String
    var muscleGroup: String
    var resistanceMode: String
    var weight: Double?
    var bodyWeight: Double?
    var reps: Int
    var sensation: String
    var comment: String?
    var coefficient: Double
    var technique: String
    var techniqueOtherLabel: String?
    var groupId: UUID?
    var tonnage: Double?
    var estimated1RM: Double?
}

struct SessionCompletionDTO: Codable {
    var startTime: Date?
    var endTime: Date?
    var simpleComment: String?
    var planApplied: Bool?
    var isAdapted: Bool
    var adaptedTitle: String?
    var adaptedKind: String?
    var setEntries: [SetEntryDTO]
}

struct CycleSessionDTO: Codable {
    var id: UUID
    var cycleId: UUID?
    var weekNumber: Int
    var weekday: Int
    var title: String
    var kind: String
    var objective: String?
    var sessionDescription: String?
    var isAdHoc: Bool
    var scheduledDate: Date?
    var exercises: [PlannedExerciseDTO]
    var completion: SessionCompletionDTO?
}

struct MealDTO: Codable {
    var dateTime: Date
    var title: String
    var mealDescription: String
    var sensation: String
}

struct TransitDTO: Codable {
    var dateTime: Date
    var bristolType: Int
    var bristolLabel: String
}

struct SleepDTO: Codable {
    var day: Date
    var wakeTime: Date?
    var wakeEnergy: String?
    var wakeStomach: String?
    var bedTime: Date?
    var bedEnergy: String?
    var bedStomach: String?
}

struct MetricDTO: Codable {
    var type: String
    var value: Double
    var date: Date
    var source: String
}

struct BodyMeasurementDTO: Codable {
    var type: String
    var value: Double
    var date: Date
}

struct WeeklyCheckInDTO: Codable {
    var weekDate: Date
    var formLevel: String?
    var formComment: String?
    var runningVolumeKm: Double?
    var averageStepsPerDay: Int?
    var note: String?
}

enum BilanExportBuilder {
    /// Construit l'export complet depuis SwiftData — tout l'historique, sans filtre de date.
    static func build(context: ModelContext) throws -> BilanExportPayload {
        let programs = try context.fetch(FetchDescriptor<TrainingProgram>())
        let cycles = try context.fetch(FetchDescriptor<Cycle>())
        let sessions = try context.fetch(FetchDescriptor<CycleSession>())
        let allSetEntries = try context.fetch(FetchDescriptor<PlannedSetEntry>())
        let orphanSetEntries = allSetEntries.filter { $0.completion == nil }
        let meals = try context.fetch(FetchDescriptor<MealLog>())
        let transitLogs = try context.fetch(FetchDescriptor<TransitLog>())
        let sleepLogs = try context.fetch(FetchDescriptor<SleepLog>())
        let metrics = try context.fetch(FetchDescriptor<MetricEntry>())
        let bodyMeasurements = try context.fetch(FetchDescriptor<BodyMeasurementEntry>())
        let weeklyCheckIns = try context.fetch(FetchDescriptor<WeeklyCheckIn>())

        return BilanExportPayload(
            exportedAt: .now,
            programs: programs.map(programDTO),
            cycles: cycles.map(cycleDTO),
            cycleSessions: sessions.map(cycleSessionDTO),
            orphanSetEntries: orphanSetEntries.map(setEntryDTO),
            meals: meals.map(mealDTO),
            transitLogs: transitLogs.map(transitDTO),
            sleepLogs: sleepLogs.map(sleepDTO),
            metricEntries: metrics.map(metricDTO),
            bodyMeasurements: bodyMeasurements.map(bodyMeasurementDTO),
            weeklyCheckIns: weeklyCheckIns.map(weeklyCheckInDTO)
        )
    }

    static func objectiveDTO(_ objective: ProgramObjective) -> ObjectiveDTO {
        ObjectiveDTO(
            category: objective.category.rawValue,
            isMeasurable: objective.isMeasurable,
            freeText: objective.freeText,
            metricType: objective.metricType?.rawValue,
            customMetricName: objective.customMetricName,
            customUnit: objective.customUnit,
            mode: objective.mode?.rawValue,
            startValue: objective.startValue,
            targetValue: objective.targetValue,
            summary: objective.summary,
            outcome: objective.outcome?.rawValue,
            outcomeDate: objective.outcomeDate
        )
    }

    static func programDTO(_ program: TrainingProgram) -> ProgramDTO {
        ProgramDTO(
            id: program.id,
            title: program.title,
            programDescription: program.programDescription,
            startDate: program.startDate,
            endDate: program.endDate,
            status: program.status.rawValue,
            principalObjectives: program.principalObjectives.map(objectiveDTO),
            secondaryObjectives: program.secondaryObjectives.map(objectiveDTO)
        )
    }

    static func cycleDTO(_ cycle: Cycle) -> CycleDTO {
        CycleDTO(
            id: cycle.id,
            programId: cycle.program?.id,
            name: cycle.name,
            startDate: cycle.startDate,
            endDate: cycle.endDate,
            type: cycle.type.rawValue,
            isActive: cycle.isActive,
            status: cycle.status.rawValue,
            notes: cycle.notes,
            isProgramPlan: cycle.isProgramPlan,
            objectifsPrincipaux: cycle.objectifsPrincipaux.map(\.rawValue),
            objectifsSecondaires: cycle.objectifsSecondaires.map(\.rawValue),
            objectives: cycle.sortedObjectives.map(objectiveDTO)
        )
    }

    static func plannedExerciseDTO(_ exercise: PlannedExercise) -> PlannedExerciseDTO {
        PlannedExerciseDTO(
            muscleGroup: exercise.muscleGroup,
            exerciseName: exercise.exerciseName,
            technique: exercise.technique.rawValue,
            resistanceMode: exercise.resistanceMode.rawValue,
            targetSets: exercise.targetSets,
            targetWeight: exercise.targetWeight,
            isRepsRange: exercise.isRepsRange,
            targetRepsMin: exercise.targetRepsMin,
            targetRepsMax: exercise.targetRepsMax,
            groupId: exercise.groupId
        )
    }

    static func setEntryDTO(_ entry: PlannedSetEntry) -> SetEntryDTO {
        SetEntryDTO(
            date: entry.date,
            exerciseName: entry.exerciseName,
            muscleGroup: entry.muscleGroup,
            resistanceMode: entry.resistanceMode.rawValue,
            weight: entry.weight,
            bodyWeight: entry.bodyWeight,
            reps: entry.reps,
            sensation: entry.sensation.label,
            comment: entry.comment,
            coefficient: entry.coefficient,
            technique: entry.technique.rawValue,
            techniqueOtherLabel: entry.techniqueOtherLabel,
            groupId: entry.groupId,
            tonnage: entry.tonnage,
            estimated1RM: entry.estimated1RM
        )
    }

    static func cycleSessionDTO(_ session: CycleSession) -> CycleSessionDTO {
        let completion: SessionCompletionDTO? = session.completion.map { completion in
            SessionCompletionDTO(
                startTime: completion.startTime,
                endTime: completion.endTime,
                simpleComment: completion.simpleComment,
                planApplied: completion.planApplied,
                isAdapted: completion.isAdapted,
                adaptedTitle: completion.adaptedTitle,
                adaptedKind: completion.adaptedKind?.rawValue,
                setEntries: completion.setEntries.map(setEntryDTO)
            )
        }
        return CycleSessionDTO(
            id: session.id,
            cycleId: session.cycle?.id,
            weekNumber: session.weekNumber,
            weekday: session.weekday,
            title: session.title,
            kind: session.kind.rawValue,
            objective: session.objective?.rawValue,
            sessionDescription: session.sessionDescription,
            isAdHoc: session.isAdHoc,
            scheduledDate: session.scheduledDate,
            exercises: session.sortedExercises.map(plannedExerciseDTO),
            completion: completion
        )
    }

    static func mealDTO(_ meal: MealLog) -> MealDTO {
        MealDTO(dateTime: meal.dateTime, title: meal.title, mealDescription: meal.mealDescription, sensation: meal.sensation.rawValue)
    }

    static func transitDTO(_ log: TransitLog) -> TransitDTO {
        TransitDTO(dateTime: log.dateTime, bristolType: log.bristolType.rawValue, bristolLabel: log.bristolType.shortLabel)
    }

    static func sleepDTO(_ log: SleepLog) -> SleepDTO {
        SleepDTO(
            day: log.day,
            wakeTime: log.wakeTime,
            wakeEnergy: log.wakeEnergy?.rawValue,
            wakeStomach: log.wakeStomach?.rawValue,
            bedTime: log.bedTime,
            bedEnergy: log.bedEnergy?.rawValue,
            bedStomach: log.bedStomach?.rawValue
        )
    }

    static func metricDTO(_ entry: MetricEntry) -> MetricDTO {
        MetricDTO(type: entry.type.rawValue, value: entry.value, date: entry.date, source: entry.source.rawValue)
    }

    static func bodyMeasurementDTO(_ entry: BodyMeasurementEntry) -> BodyMeasurementDTO {
        BodyMeasurementDTO(type: entry.type.rawValue, value: entry.value, date: entry.date)
    }

    static func weeklyCheckInDTO(_ checkIn: WeeklyCheckIn) -> WeeklyCheckInDTO {
        WeeklyCheckInDTO(
            weekDate: checkIn.weekDate,
            formLevel: checkIn.formLevel?.rawValue,
            formComment: checkIn.formComment,
            runningVolumeKm: checkIn.runningVolumeKm,
            averageStepsPerDay: checkIn.averageStepsPerDay,
            note: checkIn.note
        )
    }

    /// Encode en JSON lisible (indenté — n'a pas besoin d'être compact, personne ne le relit).
    static func encodeJSON(_ payload: BilanExportPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }
}
