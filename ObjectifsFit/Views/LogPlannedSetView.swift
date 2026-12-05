import SwiftUI
import SwiftData

/// Log d'une série réellement effectuée contre une CycleSession — même flow que LogExerciseSetView
/// (ancien système), branché sur les nouvelles données.
struct LogPlannedSetView: View {
    let completion: SessionCompletion
    let suggestedExercises: [PlannedExercise]
    /// Paliers du dropset en cours de modification ; vide pour une nouvelle saisie.
    private let editedDropset: [PlannedSetEntry]

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MetricEntry.date) private var metricEntries: [MetricEntry]
    @Query(sort: \ExerciseDefinition.name) private var exerciseLibrary: [ExerciseDefinition]

    @State private var muscleGroup: String?
    @State private var exerciseName: String = ""
    @State private var reusedFromPrevious = false

    @State private var technique: SetTechnique = .normal
    @State private var steps: [DropStep] = [DropStep(), DropStep()]
    @FocusState private var focusedField: StepField?
    @State private var isEditingSteps = false
    /// Relation `completion.setEntries` non fiable depuis une sheet — voir `LogCycleSessionView`.
    @Query private var allSetEntries: [PlannedSetEntry]

    @State private var resistanceMode: ResistanceMode = .poidsLibre

    @State private var weight: String = ""
    @State private var bodyWeight: String = ""
    @State private var addedWeight: String = ""
    @State private var reps: String = ""
    @State private var sensation: SensationLevel = .difficile
    @State private var comment: String = ""

    private struct DropStep: Identifiable {
        let id = UUID()
        var weight = ""
        var reps = ""
    }

    private enum StepField: Hashable {
        case weight(UUID)
        case reps(UUID)
    }

    init(completion: SessionCompletion, suggestedExercises: [PlannedExercise], editedDropset: [PlannedSetEntry] = []) {
        self.completion = completion
        self.suggestedExercises = suggestedExercises
        self.editedDropset = editedDropset
        guard let first = editedDropset.first else { return }
        _technique = State(initialValue: .dropset)
        _muscleGroup = State(initialValue: first.muscleGroup)
        _exerciseName = State(initialValue: first.exerciseName)
        _resistanceMode = State(initialValue: first.resistanceMode)
        _bodyWeight = State(initialValue: first.bodyWeight.map { WeightFormat.string($0) } ?? "")
        _sensation = State(initialValue: first.sensation)
        _comment = State(initialValue: first.comment ?? "")
        _steps = State(initialValue: Self.dropSteps(from: editedDropset))
    }

    private static func dropSteps(from entries: [PlannedSetEntry]) -> [DropStep] {
        entries.map { DropStep(weight: $0.weight.map { WeightFormat.string($0) } ?? "", reps: String($0.reps)) }
    }

    private var isEditing: Bool { !editedDropset.isEmpty }
    private var isDropset: Bool { technique == .dropset }

    private var latestBodyWeight: Double? {
        metricEntries.filter { $0.type == .poids }.sorted { $0.date > $1.date }.first?.value
    }

    private var defaultCoefficient: Double {
        if let definition = selectedExerciseDefinition {
            return definition.tonnageCoefficient
        }
        return BodyweightCoefficients.defaultCoefficient(forExerciseNamed: exerciseName.isEmpty ? (muscleGroup ?? "") : exerciseName)
    }

    private var previousBlock: LoggedSetBlock? {
        let entries = allSetEntries
            .filter { $0.completion?.id == completion.id }
            .sorted { $0.date < $1.date }
        return LoggedSetBlock.build(from: entries).last { $0.isDropset == isDropset }
    }

    /// Au poids du corps, il n'y a pas de charge à baisser — le cas lesté → poids du corps se
    /// saisit en "Lesté" avec 0 kg au dernier palier.
    private var availableModes: [ResistanceMode] {
        isDropset ? ResistanceMode.allCases.filter { $0 != .poidsDuCorps } : ResistanceMode.allCases
    }

    private var selectedExerciseDefinition: ExerciseDefinition? {
        exerciseLibrary.first { $0.name == exerciseName && $0.muscleGroup == muscleGroup }
    }

    private var exerciseNamesForGroup: [String] {
        guard let muscleGroup else { return [] }
        let planNames = suggestedExercises.filter { $0.muscleGroup == muscleGroup }.map(\.exerciseName)
        let libraryNames = exerciseLibrary.filter { $0.muscleGroup == muscleGroup }.map(\.name)
        return Array(Set(planNames + libraryNames)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Form {
                if !isEditing {
                    Section {
                        AppSegmentedControl(
                            options: [SetTechnique.normal, .superset, .dropset].map { ($0, $0.label) },
                            selection: $technique,
                            disabledValues: [.superset]
                        )
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }

                    if let previousBlock {
                        previousBlockBanner(previousBlock)
                    }
                }

                Section {
                    AppMenuField(
                        label: "Groupe musculaire",
                        options: MuscleGroupStyle.order.map { ($0, $0) },
                        selection: $muscleGroup,
                        required: true
                    )
                    .onChange(of: muscleGroup) { _, _ in
                        if !exerciseNamesForGroup.contains(exerciseName) { exerciseName = "" }
                    }

                    if muscleGroup != nil {
                        AppMenuField(
                            label: "Exercice",
                            options: exerciseNamesForGroup.map { ($0, $0) },
                            selection: Binding(
                                get: { exerciseName.isEmpty ? nil : exerciseName },
                                set: { exerciseName = $0 ?? "" }
                            ),
                            required: true
                        )
                    }

                    if let definition = selectedExerciseDefinition, !definition.primaryMuscles.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            (Text("Principal : ").foregroundStyle(AppTheme.textSecondary)
                                + Text(definition.primaryMuscles.joined(separator: ", ")).foregroundStyle(AppTheme.secondary))
                                .font(.app(size: 12, weight: .medium))
                            if !definition.secondaryMuscles.isEmpty {
                                (Text("Secondaire : ").foregroundStyle(AppTheme.textSecondary)
                                    + Text(definition.secondaryMuscles.joined(separator: ", ")).foregroundStyle(AppTheme.textSecondary))
                                    .font(.app(size: 12))
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                    }
                } header: { formSectionHeader("Muscle ciblé") }

                if !exerciseName.isEmpty {
                    Section {
                        AppMenuField(
                            label: "Mode",
                            options: availableModes.map { ($0, $0.rawValue) },
                            selection: $resistanceMode,
                            required: true,
                            showsLabel: false
                        )
                        if isDropset && resistanceMode == .leste {
                            weightRow(label: "Poids corps (kg)", required: true, binding: $bodyWeight)
                        }
                    } header: { formSectionHeader("Mode de résistance", required: true) }

                    if isDropset {
                        stepsSection
                        Section {
                            sensationField
                        } header: { formSectionHeader("Ressenti") }
                    } else {
                        Section {
                            weightFields
                            LabeledContent {
                                TextField("0", text: $reps)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                            } label: {
                                fieldLabel("Répétitions", required: true)
                            }
                            sensationField
                        } header: { formSectionHeader("Série") }
                    }

                    Section {
                        TextField("Optionnel", text: $comment, axis: .vertical)
                    } header: { formSectionHeader("Commentaire") }

                    if isEditing {
                        Section {
                            Button("Supprimer ce dropset", role: .destructive) {
                                editedDropset.forEach { context.delete($0) }
                                toast.showDeleted("Dropset supprimé", context: context)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Modifier le dropset" : "Nouvelle série")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Enregistrer" : "Ajouter") { save() }
                        .disabled(!canSave)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            // Mode édition natif, activé par « Modifier » : rond rouge à gauche de chaque palier.
            .environment(\.editMode, .constant(isEditingSteps && canRemoveSteps ? .active : .inactive))
            .onChange(of: technique) { _, _ in
                if !availableModes.contains(resistanceMode) { resistanceMode = .leste }
                isEditingSteps = false
                reusedFromPrevious = false
            }
            .onAppear {
                if bodyWeight.isEmpty, let latestBodyWeight {
                    bodyWeight = String(format: "%.1f", latestBodyWeight)
                }
            }
        }
    }

    private var sensationField: some View {
        AppMenuField(
            label: "Sensation",
            options: SensationLevel.allCases.map { ($0, $0.label) },
            selection: $sensation,
            required: true
        )
    }

    @ViewBuilder
    private func previousBlockBanner(_ block: LoggedSetBlock) -> some View {
        let noun = isDropset ? "le dropset précédent" : "la série précédente"
        if !reusedFromPrevious {
            Button {
                applyPrevious(block)
            } label: {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "doc.on.doc")
                        .font(.app(size: 13))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Reprendre \(noun)")
                            .font(.app(size: 13, weight: .medium))
                            .underline()
                        Text("(\(block.entries[0].exerciseName) · \(block.setChain))")
                            .font(.app(size: 13))
                    }
                }
                .foregroundStyle(AppTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(AppTheme.secondary.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        } else {
            HStack {
                Label(isDropset ? "Repris du dropset précédent" : "Repris de la série précédente", systemImage: "checkmark.circle.fill")
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(AppTheme.secondary)
                Spacer()
                Button("Annuler") { resetToBlank() }
                    .buttonStyle(.borderless)
                    .font(.app(size: 13))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    // MARK: - Paliers du dropset

    private var stepWeightLabel: String {
        switch resistanceMode {
        case .leste: return "Lest (kg)"
        case .elastique: return "Résistance (kg)"
        default: return "Poids (kg)"
        }
    }

    /// Un dropset garde au moins deux paliers : la suppression n'apparaît qu'à partir du troisième.
    private var canRemoveSteps: Bool { isDropset && !exerciseName.isEmpty && steps.count > 2 }

    private var stepsSection: some View {
        Section {
            ForEach($steps) { $step in
                let index = steps.firstIndex { $0.id == step.id } ?? 0
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .foregroundStyle(AppTheme.textSecondary)
                        .frame(width: 18, alignment: .leading)
                    stepTextField($step.weight, unit: "kg", label: stepWeightLabel, field: .weight(step.id), keyboard: .decimalPad)
                    stepTextField($step.reps, unit: "reps", label: "Répétitions", field: .reps(step.id), keyboard: .numberPad)
                }
            }
            .onDelete(perform: canRemoveSteps ? removeSteps : nil)

            Button {
                addStep()
            } label: {
                Label("Ajouter un palier", systemImage: "plus")
                    .fontWeight(.medium)
                    .foregroundStyle(AppTheme.accent)
            }
        } header: {
            HStack {
                formSectionHeader("Paliers", required: true)
                Spacer()
                if canRemoveSteps {
                    Button(isEditingSteps ? "OK" : "Modifier") {
                        focusedField = nil
                        withAnimation { isEditingSteps.toggle() }
                    }
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(AppTheme.accent)
                    .textCase(nil)
                }
            }
        }
    }

    private func stepTextField(_ text: Binding<String>, unit: String, label: String, field: StepField, keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.center)
                .focused($focusedField, equals: field)
                .fixedSize()
                .accessibilityLabel(label)
            Text(unit)
                .font(.app(size: 13))
                .foregroundStyle(AppTheme.textSecondary)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(AppTheme.neutralFill, in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(focusedField == field ? AppTheme.accent : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
        .onTapGesture { focusedField = field }
    }

    private func removeSteps(at offsets: IndexSet) {
        focusedField = nil
        steps.remove(atOffsets: offsets)
        // Sinon un troisième palier ajouté ensuite rouvrirait le mode édition tout seul.
        if steps.count <= 2 { isEditingSteps = false }
    }

    private func addStep() {
        let step = DropStep()
        steps.append(step)
        // Le champ n'existe qu'après le rendu de la nouvelle ligne.
        Task { @MainActor in focusedField = .weight(step.id) }
    }

    private var canSave: Bool {
        guard !exerciseName.isEmpty else { return false }
        guard isDropset else { return Int(reps) != nil && requiredWeightsFilled }
        if resistanceMode == .leste && parseDecimal(bodyWeight) == nil { return false }
        return steps.count >= 2 && steps.allSatisfy { parseDecimal($0.weight) != nil && Int($0.reps) != nil }
    }

    @ViewBuilder
    private var weightFields: some View {
        switch resistanceMode {
        case .poidsLibre, .machine:
            weightRow(label: "Poids (kg)", required: true, binding: $weight)
        case .poidsDuCorps:
            weightRow(
                label: "Poids corps (kg)",
                required: true,
                binding: $bodyWeight,
                notes: [
                    latestBodyWeight != nil ? "Pré-rempli depuis ta dernière pesée" : nil,
                    "Coefficient tonnage : \(String(format: "%.2f", defaultCoefficient))"
                ].compactMap { $0 }
            )
        case .leste:
            weightRow(label: "Poids corps (kg)", required: true, binding: $bodyWeight)
            weightRow(
                label: "Lest ajouté (kg)",
                required: true,
                binding: $addedWeight,
                notes: ["Coefficient tonnage (poids total) : \(String(format: "%.2f", defaultCoefficient))"]
            )
        case .elastique:
            weightRow(
                label: "Résistance (kg)",
                required: true,
                binding: $weight,
                notes: ["Indicatif, non utilisé dans les calculs de tonnage."]
            )
        }
    }

    /// Même disposition que "Répétitions" (label à gauche, valeur à droite, une seule ligne) —
    /// `.lineLimit(1)` + `.layoutPriority(1)` empêchent l'astérisque de passer à la ligne suivante
    /// en laissant le champ céder l'espace en premier. Les labels sont volontairement courts
    /// ("Poids corps", "Lest ajouté", "Résistance") pour tenir sur une ligne avec l'astérisque sans
    /// réduction de police. Les notes restent dans la même Form row que le champ pour ne pas faire
    /// apparaître de séparateur entre elles et lui.
    private func weightRow(label: String, required: Bool, binding: Binding<String>, notes: [String] = []) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent {
                TextField("0", text: binding)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            } label: {
                fieldLabel(label, required: required)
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

    private var weightValue: Double? {
        switch resistanceMode {
        case .poidsLibre, .machine, .elastique: return parseDecimal(weight)
        case .leste: return parseDecimal(addedWeight)
        case .poidsDuCorps: return nil
        }
    }

    /// Reflète les astérisques de `weightFields` : un poids marqué obligatoire là-bas doit
    /// effectivement bloquer l'enregistrement s'il est vide, sinon l'astérisque mentirait.
    private var requiredWeightsFilled: Bool {
        switch resistanceMode {
        case .poidsLibre, .machine, .elastique:
            return parseDecimal(weight) != nil
        case .poidsDuCorps:
            return parseDecimal(bodyWeight) != nil
        case .leste:
            return parseDecimal(bodyWeight) != nil && parseDecimal(addedWeight) != nil
        }
    }

    private func applyPrevious(_ block: LoggedSetBlock) {
        let entry = block.entries[0]
        muscleGroup = entry.muscleGroup
        exerciseName = entry.exerciseName
        resistanceMode = entry.resistanceMode
        sensation = entry.sensation
        bodyWeight = entry.bodyWeight.map { String(format: "%.1f", $0) } ?? bodyWeight
        if block.isDropset {
            steps = Self.dropSteps(from: block.entries)
        } else {
            reps = String(entry.reps)
            let value = entry.weight.map { String(format: "%.1f", $0) } ?? ""
            if entry.resistanceMode == .leste { addedWeight = value } else { weight = value }
        }
        reusedFromPrevious = true
    }

    private func resetToBlank() {
        muscleGroup = nil
        exerciseName = ""
        resistanceMode = .poidsLibre
        weight = ""
        addedWeight = ""
        reps = ""
        steps = [DropStep(), DropStep()]
        isEditingSteps = false
        sensation = .difficile
        reusedFromPrevious = false
    }

    private var usesBodyWeight: Bool { resistanceMode == .poidsDuCorps || resistanceMode == .leste }

    private func save() {
        guard canSave else { return }
        if isDropset {
            saveDropset()
        } else {
            guard let repsValue = Int(reps) else { return }
            insertEntry(date: .now, weight: weightValue, reps: repsValue, coefficient: usesBodyWeight ? defaultCoefficient : 1.0, note: comment, groupId: nil)
            toast.show("Série ajoutée")
        }
        dismiss()
    }

    private func saveDropset() {
        let original = editedDropset.first
        let start = original?.date ?? .now
        let groupId = original?.groupId ?? UUID()
        // Le coefficient enregistré à l'époque est conservé tant que l'exercice ne change pas.
        let coefficient: Double
        if let original, original.exerciseName == exerciseName, original.resistanceMode == resistanceMode {
            coefficient = original.coefficient
        } else {
            coefficient = usesBodyWeight ? defaultCoefficient : 1.0
        }
        editedDropset.forEach { context.delete($0) }
        for (index, step) in steps.enumerated() {
            guard let stepWeight = parseDecimal(step.weight), let stepReps = Int(step.reps) else { continue }
            insertEntry(
                date: start.addingTimeInterval(TimeInterval(index)),
                weight: stepWeight,
                reps: stepReps,
                coefficient: coefficient,
                note: index == 0 ? comment : "",
                groupId: groupId
            )
        }
        toast.show(isEditing ? "Dropset modifié" : "Dropset ajouté")
    }

    private func insertEntry(date: Date, weight: Double?, reps: Int, coefficient: Double, note: String, groupId: UUID?) {
        let entry = PlannedSetEntry(
            date: date,
            exerciseName: exerciseName,
            muscleGroup: muscleGroup ?? "",
            resistanceMode: resistanceMode,
            weight: weight,
            bodyWeight: usesBodyWeight ? parseDecimal(bodyWeight) : nil,
            reps: reps,
            sensation: sensation,
            comment: note.isEmpty ? nil : note,
            coefficient: coefficient,
            technique: technique,
            groupId: groupId
        )
        entry.completion = completion
        context.insert(entry)
    }
}
