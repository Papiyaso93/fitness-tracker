import SwiftUI
import SwiftData

/// Brouillon d'exercice planifié, avant que la séance ne soit enregistrée.
struct PlannedExerciseDraft: PlannedItem {
    let id = UUID()
    var muscleGroup: String = ""
    var exerciseName: String = ""
    var technique: SetTechnique = .normal
    var resistanceMode: ResistanceMode = .poidsLibre
    var targetSets: String = ""
    var targetWeight: String = ""
    var isRepsRange: Bool = true
    var targetRepsMin: String = ""
    var targetRepsMax: String = ""
    var groupId: UUID?

    var plannedSets: Int { Int(targetSets) ?? 0 }
    var plannedWeight: Double? { parseDecimal(targetWeight) }
    var repsLabel: String { isRepsRange ? "\(targetRepsMin)-\(targetRepsMax)" : targetRepsMin }
}

/// Un exercice en cours de saisie dans le formulaire de planification.
private struct ExerciseTarget: Identifiable {
    let id = UUID()
    var muscleGroup: String?
    var exerciseName = ""
    var resistanceMode: ResistanceMode = .poidsLibre
    var weight = ""
    var isRepsRange = true
    var repsMin = ""
    var repsMax = ""

    var isComplete: Bool {
        !exerciseName.isEmpty
            && (resistanceMode == .poidsDuCorps || parseDecimal(weight) != nil)
            && Int(repsMin) != nil
            && (!isRepsRange || Int(repsMax) != nil)
    }

    func draft(technique: SetTechnique, sets: String, groupId: UUID?) -> PlannedExerciseDraft {
        PlannedExerciseDraft(
            muscleGroup: muscleGroup ?? "",
            exerciseName: exerciseName,
            technique: technique,
            resistanceMode: resistanceMode,
            targetSets: sets,
            targetWeight: resistanceMode == .poidsDuCorps ? "" : weight,
            isRepsRange: isRepsRange,
            targetRepsMin: repsMin,
            targetRepsMax: isRepsRange ? repsMax : repsMin,
            groupId: groupId
        )
    }
}

/// Formulaire d'ajout à une séance de musculation planifiée : exercice, superset ou dropset.
struct AddPlannedExerciseView: View {
    /// Un exercice, les exercices d'un superset, ou les paliers d'un dropset.
    let onSave: ([PlannedExerciseDraft]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExerciseDefinition.name) private var exerciseLibrary: [ExerciseDefinition]

    @State private var technique: SetTechnique = .normal
    @State private var sets = ""
    /// L'exercice des onglets Classique et Dropset.
    @State private var single = ExerciseTarget()
    @State private var supersetExercises = [ExerciseTarget(), ExerciseTarget()]
    @State private var steps = DropStep.initial
    @State private var isEditingList = false

    private func exerciseNames(for muscleGroup: String?) -> [String] {
        guard let muscleGroup else { return [] }
        return exerciseLibrary
            .filter { $0.muscleGroup == muscleGroup }
            .map(\.name)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var canRemoveExercises: Bool { technique == .superset && supersetExercises.count > 2 }
    private var canRemoveSteps: Bool { technique == .dropset && steps.count > 2 }

    private var canSave: Bool {
        guard Int(sets) != nil else { return false }
        switch technique {
        case .superset:
            return supersetExercises.allSatisfy(\.isComplete)
        case .dropset:
            return !single.exerciseName.isEmpty && single.resistanceMode != .poidsDuCorps && steps.allSatisfy(\.isComplete)
        default:
            return single.isComplete
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AppSegmentedControl(
                        options: [SetTechnique.normal, .superset, .dropset].map { ($0, $0.label) },
                        selection: $technique
                    )
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    LabeledContent {
                        TextField("0", text: $sets)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        fieldLabel("Nombre de séries", required: true)
                    }
                } header: { formSectionHeader("Séries") }

                switch technique {
                case .superset:
                    supersetSections
                case .dropset:
                    exerciseSection($single, title: "Exercice", withTargets: false) { EmptyView() }
                    if !single.exerciseName.isEmpty {
                        DropStepsSection(
                            steps: $steps,
                            isEditing: $isEditingList,
                            weightLabel: single.resistanceMode == .leste ? "Lest (kg)" : "Poids (kg)"
                        )
                    }
                default:
                    exerciseSection($single, title: "Exercice", withTargets: true) { EmptyView() }
                }
            }
            .navigationTitle("Nouvel exercice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        onSave(drafts())
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .environment(\.editMode, .constant(isEditingList && (canRemoveExercises || canRemoveSteps) ? .active : .inactive))
            .onChange(of: technique) { _, newValue in
                isEditingList = false
                // Au poids du corps, il n'y a pas de charge à baisser d'un palier à l'autre.
                if newValue == .dropset && single.resistanceMode == .poidsDuCorps { single.resistanceMode = .leste }
            }
        }
    }

    @ViewBuilder
    private var supersetSections: some View {
        if isEditingList && canRemoveExercises {
            // iOS ne supprime que des lignes : en mode « Modifier », chaque exercice en devient une.
            Section {
                ForEach(supersetExercises) { target in
                    let number = (supersetExercises.firstIndex { $0.id == target.id } ?? 0) + 1
                    Text("\(number). \(target.exerciseName.isEmpty ? "Exercice à choisir" : target.exerciseName)")
                }
                .onDelete { offsets in
                    supersetExercises.remove(atOffsets: offsets)
                    if supersetExercises.count <= 2 { isEditingList = false }
                }
            } header: {
                HStack {
                    formSectionHeader("Exercices")
                    Spacer()
                    EditListButton(isEditing: $isEditingList)
                }
            }
        } else {
            ForEach($supersetExercises) { $target in
                let index = supersetExercises.firstIndex { $0.id == target.id } ?? 0
                exerciseSection($target, title: "Exercice \(index + 1)", withTargets: true) {
                    if index == 0 && canRemoveExercises { EditListButton(isEditing: $isEditingList) }
                }
            }
            Section {
                AddRowButton(title: "Ajouter un exercice") { supersetExercises.append(ExerciseTarget()) }
            }
        }
    }

    /// `withTargets` : charge et répétitions visées, remplacées par les paliers en dropset.
    private func exerciseSection<Action: View>(
        _ target: Binding<ExerciseTarget>,
        title: String,
        withTargets: Bool,
        @ViewBuilder headerAction: () -> Action
    ) -> some View {
        let value = target.wrappedValue
        let action = headerAction()
        return Section {
            AppMenuField(
                label: "Groupe musculaire",
                options: MuscleGroupStyle.order.map { ($0, $0) },
                selection: target.muscleGroup,
                required: true
            )
            .onChange(of: value.muscleGroup) { _, group in
                if !exerciseNames(for: group).contains(target.wrappedValue.exerciseName) { target.wrappedValue.exerciseName = "" }
            }

            if value.muscleGroup != nil {
                AppMenuField(
                    label: "Exercice",
                    options: exerciseNames(for: value.muscleGroup).map { ($0, $0) },
                    selection: Binding(
                        get: { value.exerciseName.isEmpty ? nil : value.exerciseName },
                        set: { target.wrappedValue.exerciseName = $0 ?? "" }
                    ),
                    required: true
                )
            }

            if !value.exerciseName.isEmpty {
                AppMenuField(
                    label: "Mode",
                    options: ResistanceMode.allCases.filter { withTargets || $0 != .poidsDuCorps }.map { ($0, $0.rawValue) },
                    selection: target.resistanceMode,
                    required: true
                )
                if withTargets {
                    targetFields(target)
                }
            }
        } header: {
            HStack {
                formSectionHeader(title)
                Spacer()
                action
            }
        }
    }

    @ViewBuilder
    private func targetFields(_ target: Binding<ExerciseTarget>) -> some View {
        let value = target.wrappedValue
        if value.resistanceMode != .poidsDuCorps {
            WeightRow(label: value.resistanceMode == .leste ? "Lest ajouté (kg)" : "Poids cible (kg)", binding: target.weight)
        }
        AppSegmentedControl(options: [(true, "Fourchette"), (false, "Précis")], selection: target.isRepsRange)
            .listRowInsets(EdgeInsets())
            .padding(4)
        repsRow(value.isRepsRange ? "Min" : "Répétitions", text: target.repsMin)
        if value.isRepsRange {
            repsRow("Max", text: target.repsMax)
        }
    }

    private func repsRow(_ label: String, text: Binding<String>) -> some View {
        LabeledContent {
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        } label: {
            fieldLabel(label, required: true)
        }
    }

    private func drafts() -> [PlannedExerciseDraft] {
        switch technique {
        case .superset:
            let groupId = UUID()
            return supersetExercises.map { $0.draft(technique: .superset, sets: sets, groupId: groupId) }
        case .dropset:
            let groupId = UUID()
            return steps.map { step in
                var palier = single
                palier.weight = step.weight
                palier.isRepsRange = false
                palier.repsMin = step.reps
                return palier.draft(technique: .dropset, sets: sets, groupId: groupId)
            }
        default:
            return [single.draft(technique: .normal, sets: sets, groupId: nil)]
        }
    }
}
