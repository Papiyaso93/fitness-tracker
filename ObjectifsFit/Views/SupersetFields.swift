import SwiftUI

/// Saisie d'un exercice à l'intérieur d'un superset, tant qu'il n'est pas enregistré.
struct ExerciseDraft: Identifiable {
    let id = UUID()
    var muscleGroup: String?
    var exerciseName = ""
    var resistanceMode: ResistanceMode = .poidsLibre
    var weight = ""
    var bodyWeight = ""
    var addedWeight = ""
    var reps = ""
    /// L'entrée d'origine en modification : son coefficient est conservé tant que l'exercice ne change pas.
    private var original: (name: String, mode: ResistanceMode, coefficient: Double)?

    init(bodyWeight: String = "") {
        self.bodyWeight = bodyWeight
    }

    init(entry: PlannedSetEntry, fallbackBodyWeight: String = "") {
        muscleGroup = entry.muscleGroup
        exerciseName = entry.exerciseName
        resistanceMode = entry.resistanceMode
        let value = entry.weight.map { WeightFormat.string($0) } ?? ""
        if entry.resistanceMode == .leste { addedWeight = value } else { weight = value }
        bodyWeight = entry.bodyWeight.map { WeightFormat.string($0) } ?? fallbackBodyWeight
        reps = String(entry.reps)
        original = (entry.exerciseName, entry.resistanceMode, entry.coefficient)
    }

    var usesBodyWeight: Bool { resistanceMode == .poidsDuCorps || resistanceMode == .leste }

    var weightValue: Double? {
        switch resistanceMode {
        case .poidsLibre, .machine, .elastique: return parseDecimal(weight)
        case .leste: return parseDecimal(addedWeight)
        case .poidsDuCorps: return nil
        }
    }

    var isComplete: Bool {
        guard muscleGroup != nil, !exerciseName.isEmpty, Int(reps) != nil else { return false }
        if usesBodyWeight && parseDecimal(bodyWeight) == nil { return false }
        return resistanceMode == .poidsDuCorps || weightValue != nil
    }

    func coefficient(default defaultValue: Double) -> Double {
        if let original, original.name == exerciseName, original.mode == resistanceMode {
            return original.coefficient
        }
        return usesBodyWeight ? defaultValue : 1.0
    }
}

/// La section d'un exercice du superset : muscle, exercice, mode, charge et répétitions.
struct SupersetExerciseSection<HeaderAction: View>: View {
    @Binding var draft: ExerciseDraft
    let number: Int
    let exerciseNames: (String?) -> [String]
    @ViewBuilder var headerAction: HeaderAction

    var body: some View {
        Section {
            AppMenuField(
                label: "Groupe musculaire",
                options: MuscleGroupStyle.order.map { ($0, $0) },
                selection: $draft.muscleGroup,
                required: true
            )
            .onChange(of: draft.muscleGroup) { _, group in
                if !exerciseNames(group).contains(draft.exerciseName) { draft.exerciseName = "" }
            }

            if draft.muscleGroup != nil {
                AppMenuField(
                    label: "Exercice",
                    options: exerciseNames(draft.muscleGroup).map { ($0, $0) },
                    selection: Binding(
                        get: { draft.exerciseName.isEmpty ? nil : draft.exerciseName },
                        set: { draft.exerciseName = $0 ?? "" }
                    ),
                    required: true
                )
            }

            if !draft.exerciseName.isEmpty {
                AppMenuField(
                    label: "Mode",
                    options: ResistanceMode.allCases.map { ($0, $0.rawValue) },
                    selection: $draft.resistanceMode,
                    required: true
                )
                weightFields
                LabeledContent {
                    TextField("0", text: $draft.reps)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                } label: {
                    fieldLabel("Répétitions", required: true)
                }
            }
        } header: {
            HStack {
                formSectionHeader("Exercice \(number)")
                Spacer()
                headerAction
            }
        }
    }

    @ViewBuilder
    private var weightFields: some View {
        switch draft.resistanceMode {
        case .poidsLibre, .machine:
            WeightRow(label: "Poids (kg)", binding: $draft.weight)
        case .poidsDuCorps:
            WeightRow(label: "Poids corps (kg)", binding: $draft.bodyWeight)
        case .leste:
            WeightRow(label: "Poids corps (kg)", binding: $draft.bodyWeight)
            WeightRow(label: "Lest ajouté (kg)", binding: $draft.addedWeight)
        case .elastique:
            WeightRow(label: "Résistance (kg)", binding: $draft.weight)
        }
    }
}

/// Même disposition que "Répétitions" (label à gauche, valeur à droite, une seule ligne) —
/// `.lineLimit(1)` + `.layoutPriority(1)` empêchent l'astérisque de passer à la ligne suivante
/// en laissant le champ céder l'espace en premier. Les labels sont volontairement courts
/// ("Poids corps", "Lest ajouté", "Résistance") pour tenir sur une ligne avec l'astérisque sans
/// réduction de police. Les notes restent dans la même Form row que le champ pour ne pas faire
/// apparaître de séparateur entre elles et lui.
struct WeightRow: View {
    let label: String
    @Binding var binding: String
    var notes: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent {
                TextField("0", text: $binding)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            } label: {
                fieldLabel(label, required: true)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            ForEach(notes, id: \.self) { note in
                Text(note)
                    .font(.app(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }
}
