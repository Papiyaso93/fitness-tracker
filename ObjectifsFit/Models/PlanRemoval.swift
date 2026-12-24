import Foundation
import SwiftData

/// Suppression d'éléments du plan (programme, cycle, séance). Règle de l'app : ce qui a été saisi
/// ne s'efface jamais avec le plan. Une séance sans saisie est supprimée, une séance saisie est
/// détachée de son cycle et reste à sa date comme séance hors programme.
enum PlanRemoval {

    static func delete(_ session: CycleSession, context: ModelContext) {
        guard let completion = session.completion else {
            context.delete(session)
            return
        }
        session.adHocDate = session.scheduledDate ?? completion.startTime ?? completion.endTime ?? .now
        session.isAdHoc = true
        session.cycle?.trainingSessions.removeAll { $0.id == session.id }
        session.cycle = nil
    }

    static func delete(_ cycle: Cycle, context: ModelContext) {
        for session in sessions(of: cycle, context: context) where session.completion != nil {
            delete(session, context: context)
        }
        context.delete(cycle)
    }

    static func delete(_ program: TrainingProgram, context: ModelContext) {
        let programId = program.id
        let cycles = ((try? context.fetch(FetchDescriptor<Cycle>())) ?? []).filter { $0.program?.id == programId }
        for cycle in cycles {
            delete(cycle, context: context)
        }
        context.delete(program)
    }

    /// Passe par une requête plutôt que par `cycle.trainingSessions`, pas toujours à jour.
    static func sessions(of cycle: Cycle, context: ModelContext) -> [CycleSession] {
        let cycleId = cycle.id
        return ((try? context.fetch(FetchDescriptor<CycleSession>())) ?? []).filter { $0.cycle?.id == cycleId }
    }
}
