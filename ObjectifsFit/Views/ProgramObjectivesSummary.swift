import SwiftUI
import SwiftData

/// Résumé des objectifs principaux sur la carte d'un programme : un segment par objectif et une
/// ligne de texte. En cours ou à venir : segments neutres et « 3 objectifs ». Terminé : segments
/// verts (atteint) ou rouges (non atteint) et « 2 objectifs atteints sur 3 ».
struct ProgramObjectivesSummary: View {
    let program: TrainingProgram

    @Query(sort: \BodyMeasurementEntry.date, order: .reverse) private var allEntries: [BodyMeasurementEntry]

    private var objectives: [ProgramObjective] { program.principalObjectives }
    private var isFinished: Bool { program.status == .termine }

    /// Dernière mesure du programme : pour un programme terminé, la dernière prise jusqu'à 7 jours
    /// après sa fin (fenêtre du bilan), pour qu'une mesure ultérieure ne change pas le résultat.
    private func latestValue(for objective: ProgramObjective) -> Double? {
        guard let type = objective.trackedMetric else { return nil }
        let limit = program.endDate.map { $0.addingTimeInterval(7 * 86400) }
        return allEntries.first { entry in
            entry.type == type && (limit.map { entry.date <= $0 } ?? true)
        }?.value
    }

    private var achievedFlags: [Bool] {
        objectives.map { $0.isAchieved(latestValue: latestValue(for: $0)) }
    }

    var body: some View {
        if !objectives.isEmpty {
            let flags = achievedFlags
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(Array(objectives.enumerated()), id: \.element.id) { index, _ in
                        Capsule()
                            .fill(segmentColor(achieved: flags[index]))
                            .frame(height: 5)
                    }
                }
                Text(label(achievedCount: flags.filter { $0 }.count))
                    .font(.app(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
            }
                    }
    }

    private func segmentColor(achieved: Bool) -> Color {
        guard isFinished else { return AppTheme.border }
        return achieved ? AppTheme.progressFill : AppTheme.negativeFill
    }

    private func label(achievedCount: Int) -> String {
        let total = objectives.count
        if isFinished {
            return "\(achievedCount) objectif\(achievedCount > 1 ? "s" : "") atteint\(achievedCount > 1 ? "s" : "") sur \(total)"
        }
        return "\(total) objectif\(total > 1 ? "s" : "")"
    }
}
