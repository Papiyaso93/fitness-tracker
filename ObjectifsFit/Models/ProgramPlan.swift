import Foundation
import SwiftData

extension TrainingProgram {
    /// Plan du programme : les semaines planifiées qui ne sont dans aucun cycle.
    var planCycle: Cycle? { cycles.first { $0.isProgramPlan } }

    /// Les vrais cycles (découpage optionnel), dans l'ordre chronologique.
    var regularCycles: [Cycle] {
        cycles.filter { !$0.isProgramPlan }.sorted { $0.startDate < $1.startDate }
    }
}

enum ProgramPlan {
    static func monday(of date: Date) -> Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date) // 1 = dimanche
        let daysSinceMonday = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -daysSinceMonday, to: calendar.startOfDay(for: date)) ?? date
    }

    /// Crée le plan du programme s'il n'existe pas encore (une semaine, qu'on prolonge ensuite).
    @discardableResult
    static func ensurePlan(for program: TrainingProgram, context: ModelContext) -> Cycle {
        if let plan = program.planCycle { return plan }
        let start = monday(of: program.startDate ?? .now)
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
        let plan = Cycle(name: program.title, startDate: start, endDate: end, type: .standard, program: program)
        plan.isProgramPlan = true
        context.insert(plan)
        return plan
    }

    static func addWeek(to plan: Cycle) {
        plan.endDate = Calendar.current.date(byAdding: .day, value: 7, to: plan.endDate) ?? plan.endDate
    }

    /// Un jour de semaine du plan tombe-t-il dans un vrai cycle ? (pour masquer les semaines reprises)
    static func isCovered(weekNumber: Int, of plan: Cycle, by cycles: [Cycle]) -> Bool {
        guard let monday = plan.date(forWeek: weekNumber, weekday: 2),
              let sunday = Calendar.current.date(byAdding: .day, value: 6, to: monday) else { return false }
        return cycles.contains { $0.startDate.isOnOrBefore(sunday) && monday.isOnOrBefore($0.endDate) }
    }

    /// Semaines du plan à afficher : celles qui ont des séances, ou qui ne sont pas reprises par un cycle.
    static func visibleWeeks(of plan: Cycle, cycles: [Cycle], sessions: [CycleSession]) -> [Int] {
        (1...plan.weekCount).filter { week in
            let hasSessions = sessions.contains { $0.cycle?.id == plan.id && $0.weekNumber == week }
            return hasSessions || !isCovered(weekNumber: week, of: plan, by: cycles)
        }
    }

    /// Séances du plan qui tombent dans la période d'un futur cycle (du lundi de sa première semaine
    /// à sa fin) : ce cycle les reprend.
    static func adoptableSessions(program: TrainingProgram, cycleStart: Date, cycleEnd: Date) -> [(session: CycleSession, date: Date)] {
        guard let plan = program.planCycle else { return [] }
        let first = monday(of: cycleStart)
        var result: [(CycleSession, Date)] = []
        for session in plan.trainingSessions where !session.isAdHoc {
            guard let date = plan.date(forWeek: session.weekNumber, weekday: session.weekday),
                  first.isOnOrBefore(date), date.isOnOrBefore(cycleEnd) else { continue }
            result.append((session, date))
        }
        return result
    }

    /// Rattache au cycle les séances du plan qu'il couvre, avec leurs saisies (seuls le cycle et le
    /// numéro de semaine changent, pas la date réelle). Renvoie le nombre de séances reprises.
    @discardableResult
    static func adopt(into cycle: Cycle, program: TrainingProgram) -> Int {
        let sessions = adoptableSessions(program: program, cycleStart: cycle.startDate, cycleEnd: cycle.endDate)
        for (session, date) in sessions {
            session.cycle = cycle
            session.weekNumber = cycle.weekNumber(for: date)
        }
        return sessions.count
    }
}
