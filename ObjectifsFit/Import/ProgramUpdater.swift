import Foundation
import SwiftData

/// Met à jour le plan (programmes, cycles, séances à venir) à partir d'un fichier au format de
/// l'export, en reconnaissant chaque élément à son identifiant. Une séance saisie ou passée n'est
/// jamais modifiée. Ce qui n'existe pas encore est ajouté par `BilanRestoreImporter`.
enum ProgramUpdater {

    struct Preview {
        var updatedPrograms: [String] = []
        var updatedCycles: [String] = []
        var newPrograms: [String] = []
        var newCycles: [String] = []
        var modifiedSessions: [String] = []
        var addedSessions: [String] = []
        var removedSessions: [String] = []
        /// Séances saisies des cycles concernés, dont celles que le fichier voulait changer.
        var protectedCount = 0
        var protectedChangesIgnored = 0
        var warnings: [String] = []

        var hasChanges: Bool {
            !(updatedPrograms + updatedCycles + newPrograms + newCycles
              + modifiedSessions + addedSessions + removedSessions).isEmpty
        }
    }

    static func read(url: URL) throws -> BilanExportPayload {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw BilanRestoreImporter.RestoreError.cannotReadFile }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BilanExportPayload.self, from: data)
    }

    /// Ce que ferait `apply`, sans rien modifier.
    static func preview(_ payload: BilanExportPayload, context: ModelContext, today: Date = .now) throws -> Preview {
        try run(payload, context: context, today: today, applying: false)
    }

    @discardableResult
    static func apply(_ payload: BilanExportPayload, context: ModelContext, today: Date = .now) throws -> Preview {
        let result = try run(payload, context: context, today: today, applying: true)
        _ = try BilanRestoreImporter.restore(payload: payload, context: context)
        try context.save()
        return result
    }

    private static func run(_ payload: BilanExportPayload, context: ModelContext, today: Date, applying: Bool) throws -> Preview {
        var preview = Preview()
        let programs = try context.fetch(FetchDescriptor<TrainingProgram>())
        let cycles = try context.fetch(FetchDescriptor<Cycle>())
        let sessions = try context.fetch(FetchDescriptor<CycleSession>())
        let programsById = Dictionary(programs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let cyclesById = Dictionary(cycles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let sessionsById = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let cycleNames = Dictionary(
            cycles.map { ($0.id, $0.name) } + payload.cycles.map { ($0.id, $0.name) },
            uniquingKeysWith: { _, new in new }
        )
        func label(cycleId: UUID?, week: Int, weekday: Int, title: String) -> String {
            let cycle = cycleId.flatMap { cycleNames[$0] } ?? "Hors cycle"
            return "\(cycle) · S\(week) \(Weekday.label(for: weekday)) · \(title)"
        }

        // Séances : calculées avant la mise à jour des cycles, pour juger "passée ou à venir" sur
        // les dates actuelles.
        var toModify: [(CycleSession, CycleSessionDTO)] = []
        for dto in payload.cycleSessions {
            guard let session = sessionsById[dto.id] else {
                preview.addedSessions.append(label(cycleId: dto.cycleId, week: dto.weekNumber, weekday: dto.weekday, title: dto.title))
                continue
            }
            let differs = planDiffers(session, dto)
            if session.completion != nil {
                if differs { preview.protectedChangesIgnored += 1 }
            } else if differs, isEditable(session, today: today) {
                toModify.append((session, dto))
                preview.modifiedSessions.append(label(cycleId: dto.cycleId, week: dto.weekNumber, weekday: dto.weekday, title: dto.title))
            }
        }

        // Séances à venir d'un cycle présent dans le fichier, mais qui n'y figurent plus.
        let fileCycleIds = Set(payload.cycles.map(\.id))
        let fileSessionIds = Set(payload.cycleSessions.map(\.id))
        var toRemove: [CycleSession] = []
        for session in sessions {
            guard let cycleId = session.cycle?.id, fileCycleIds.contains(cycleId) else { continue }
            if session.completion != nil {
                preview.protectedCount += 1
            } else if !fileSessionIds.contains(session.id), isEditable(session, today: today) {
                toRemove.append(session)
                preview.removedSessions.append(label(cycleId: cycleId, week: session.weekNumber, weekday: session.weekday, title: session.title))
            }
        }

        for dto in payload.programs {
            guard let program = programsById[dto.id] else {
                preview.newPrograms.append(dto.title)
                continue
            }
            let objectivesChanged = keys(program.principalObjectives) != keys(dto.principalObjectives)
                || keys(program.secondaryObjectives) != keys(dto.secondaryObjectives)
            let changed = objectivesChanged
                || program.title != dto.title
                || (program.programDescription ?? "") != (dto.programDescription ?? "")
                || !sameDay(program.startDate, dto.startDate)
                || !sameDay(program.endDate, dto.endDate)
            guard changed else { continue }
            preview.updatedPrograms.append(dto.title)
            guard applying else { continue }
            program.title = dto.title
            program.programDescription = dto.programDescription
            program.startDate = dto.startDate
            program.endDate = dto.endDate
            if objectivesChanged {
                let answers = answers(of: program.objectives)
                program.objectives.forEach { context.delete($0) }
                insert(dto.principalObjectives, category: .principal, context: context, answers: answers) { $0.program = program }
                insert(dto.secondaryObjectives, category: .indicateur, context: context, answers: answers) { $0.program = program }
            }
        }

        for dto in payload.cycles {
            guard let cycle = cyclesById[dto.id] else {
                preview.newCycles.append(dto.name)
                continue
            }
            // Les dates des séances saisies sont calculées depuis celles du cycle.
            let loggedWeeks = sessions.filter { $0.cycle?.id == cycle.id && $0.completion != nil }.map(\.weekNumber)
            var startDate = dto.startDate
            var endDate = dto.endDate
            if let lastLoggedWeek = loggedWeeks.max() {
                if !sameDay(cycle.startDate, dto.startDate) {
                    startDate = cycle.startDate
                    endDate = cycle.endDate
                    preview.warnings.append("\(cycle.name) : les dates sont conservées, des séances y sont déjà saisies.")
                } else if weekCount(from: startDate, to: endDate) < lastLoggedWeek {
                    endDate = cycle.endDate
                    preview.warnings.append("\(cycle.name) : la durée est conservée, des séances sont saisies jusqu'en semaine \(lastLoggedWeek).")
                }
            }
            let objectivesChanged = keys(cycle.sortedObjectives) != keys(dto.objectives)
            let principales = dto.objectifsPrincipaux.compactMap(PhysicalQuality.init(rawValue:))
            let secondaires = dto.objectifsSecondaires.compactMap(PhysicalQuality.init(rawValue:))
            let type = CycleType(rawValue: dto.type) ?? cycle.type
            let changed = objectivesChanged
                || cycle.name != dto.name
                || cycle.type != type
                || (cycle.notes ?? "") != (dto.notes ?? "")
                || Set(cycle.objectifsPrincipaux) != Set(principales)
                || Set(cycle.objectifsSecondaires) != Set(secondaires)
                || !sameDay(cycle.startDate, startDate)
                || !sameDay(cycle.endDate, endDate)
            guard changed else { continue }
            preview.updatedCycles.append(dto.name)
            guard applying else { continue }
            cycle.name = dto.name
            cycle.type = type
            cycle.notes = dto.notes
            cycle.objectifsPrincipaux = principales
            cycle.objectifsSecondaires = secondaires
            cycle.startDate = startDate
            cycle.endDate = endDate
            if objectivesChanged {
                let answers = answers(of: cycle.objectives)
                cycle.objectives.forEach { context.delete($0) }
                insert(dto.objectives, category: .principal, context: context, answers: answers) { $0.cycle = cycle }
            }
        }

        if applying {
            for (session, dto) in toModify {
                update(session, with: dto, context: context)
            }
            for session in toRemove {
                context.delete(session)
            }
        }
        return preview
    }

    /// Modifiable : aucune saisie, rattachée à un cycle, et prévue aujourd'hui ou plus tard.
    private static func isEditable(_ session: CycleSession, today: Date) -> Bool {
        guard session.completion == nil, session.cycle != nil, !session.isAdHoc, let date = session.scheduledDate else { return false }
        return date.isOnOrAfter(today)
    }

    private static func planDiffers(_ session: CycleSession, _ dto: CycleSessionDTO) -> Bool {
        let current = BilanExportBuilder.cycleSessionDTO(session)
        return current.weekNumber != dto.weekNumber
            || current.weekday != dto.weekday
            || current.title != dto.title
            || current.kind != dto.kind
            || (current.objective ?? "") != (dto.objective ?? "")
            || (current.sessionDescription ?? "") != (dto.sessionDescription ?? "")
            || current.exercises != dto.exercises
    }

    private static func update(_ session: CycleSession, with dto: CycleSessionDTO, context: ModelContext) {
        session.weekNumber = dto.weekNumber
        session.weekday = dto.weekday
        session.title = dto.title
        session.kind = SessionKind(rawValue: dto.kind) ?? session.kind
        session.objective = dto.objective.flatMap(PhysicalQuality.init(rawValue:))
        session.sessionDescription = dto.sessionDescription
        session.exercises.forEach { context.delete($0) }
        for (index, exerciseDTO) in dto.exercises.enumerated() {
            let exercise = BilanRestoreImporter.makeExercise(exerciseDTO, order: index)
            context.insert(exercise)
            exercise.session = session
        }
    }

    /// Réponses « Atteint / Pas atteint » déjà saisies, retrouvées par définition d'objectif : un
    /// objectif recréé à l'identique par la mise à jour ne doit pas perdre ce qui a été répondu.
    private static func answers(of objectives: [ProgramObjective]) -> [String: (ObjectiveOutcome, Date)] {
        var result: [String: (ObjectiveOutcome, Date)] = [:]
        for objective in objectives {
            guard let outcome = objective.outcome else { continue }
            result[keys([objective])[0]] = (outcome, objective.outcomeDate ?? .now)
        }
        return result
    }

    private static func insert(_ dtos: [ObjectiveDTO], category: ObjectiveCategory, context: ModelContext, answers: [String: (ObjectiveOutcome, Date)], attach: (ProgramObjective) -> Void) {
        for (index, dto) in dtos.enumerated() {
            let objective = BilanRestoreImporter.makeObjective(dto, category: category, order: index)
            if objective.outcome == nil, let kept = answers[keys([dto])[0]] {
                objective.setOutcome(kept.0, on: kept.1)
            }
            context.insert(objective)
            attach(objective)
        }
    }

    private static func keys(_ objectives: [ProgramObjective]) -> [String] {
        keys(objectives.map(BilanExportBuilder.objectiveDTO))
    }

    private static func keys(_ objectives: [ObjectiveDTO]) -> [String] {
        objectives.map {
            [String($0.isMeasurable), $0.freeText ?? "", $0.metricType ?? "", $0.customMetricName ?? "",
             $0.customUnit ?? "", $0.mode ?? "", $0.startValue.map { String($0) } ?? "", $0.targetValue.map { String($0) } ?? ""]
                .joined(separator: "|")
        }
    }

    private static func sameDay(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return Calendar.current.isDate(a, inSameDayAs: b)
        default: return false
        }
    }

    private static func weekCount(from start: Date, to end: Date) -> Int {
        let days = Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0
        return max(1, Int((Double(days) / 7).rounded(.up)))
    }
}
