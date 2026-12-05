import SwiftUI

/// Contour sans fond, pour ne pas le confondre avec la pastille du groupe musculaire.
struct TechniqueTag: View {
    let technique: SetTechnique

    var body: some View {
        // Pas de `Label` : dans une liste, il réserve à l'icône une colonne qui l'éloigne du texte.
        HStack(spacing: 3) {
            Image(systemName: technique == .superset ? "repeat" : "arrow.down.right")
            Text(technique.label)
        }
        .font(.app(size: 11, weight: .medium))
        .foregroundStyle(AppTheme.textPrimary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(AppTheme.textPrimary, lineWidth: 1))
        .fixedSize()
    }
}

/// Muscle, nom, mode puis charge et répétitions : le même résumé pour la séance et son plan.
/// Le tag suit le nom de l'exercice ; si les deux ne tiennent pas sur une ligne, il passe dessous.
struct ExerciseSummaryView: View {
    let muscleGroup: String
    let name: String
    let mode: ResistanceMode
    let details: String
    var tag: SetTechnique?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !muscleGroup.isEmpty {
                MuscleGroupTag(group: muscleGroup)
            }
            title
            VStack(alignment: .leading, spacing: 2) {
                Text(mode.rawValue)
                    .foregroundStyle(AppTheme.textSecondary)
                Text(details)
                    .foregroundStyle(AppTheme.textPrimary)
            }
            .font(.app(size: 12))
        }
    }

    @ViewBuilder
    private var title: some View {
        let text = Text(name)
            .foregroundStyle(AppTheme.textPrimary)
            .fontWeight(.medium)
        if let tag {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    text.lineLimit(1)
                    TechniqueTag(technique: tag)
                }
                VStack(alignment: .leading, spacing: 4) {
                    text
                    TechniqueTag(technique: tag)
                }
            }
        } else {
            text
        }
    }
}

extension View {
    /// La barre qui relie les exercices enchaînés d'un superset.
    func supersetBar() -> some View {
        padding(.leading, 13)
            .overlay(alignment: .leading) {
                Capsule().fill(AppTheme.accent).frame(width: 3)
            }
    }
}

/// Un bloc du plan d'une séance (exercice seul, superset ou dropset), nombre de séries à droite.
struct PlannedBlockView<Item: PlannedItem>: View {
    let block: PlannedBlock<Item>

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            content
            Spacer(minLength: 0)
            Text(block.setsLabel)
                .font(.app(size: 12))
                .foregroundStyle(AppTheme.textSecondary)
                .fixedSize()
        }
    }

    @ViewBuilder
    private var content: some View {
        if block.technique == .superset {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(block.items.enumerated()), id: \.element.id) { index, item in
                    summary(item, details: item.targetLabel, tag: index == 0 ? .superset : nil)
                }
            }
            .supersetBar()
        } else {
            summary(
                block.items[0],
                details: block.items.map(\.targetLabel).joined(separator: " → "),
                tag: block.technique == .dropset ? .dropset : nil
            )
        }
    }

    private func summary(_ item: Item, details: String, tag: SetTechnique?) -> some View {
        ExerciseSummaryView(muscleGroup: item.muscleGroup, name: item.exerciseName, mode: item.resistanceMode, details: details, tag: tag)
    }
}
