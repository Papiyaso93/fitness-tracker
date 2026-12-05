import SwiftUI
import SwiftData

/// Log d'une série réellement effectuée contre une CycleSession — même flow que LogExerciseSetView
/// (ancien système), branché sur les nouvelles données.
struct LogPlannedSetView: View {
    let completion: SessionCompletion
    let suggestedExercises: [PlannedExercise]
    /// Entrées du dropset ou du superset en cours de modification ; vide pour une nouvelle saisie.
    private let editedEntries: [PlannedSetEntry]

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
    @State private var supersetExercises: [ExerciseDraft] = [ExerciseDraft(), ExerciseDraft()]
    /// Mode « Modifier » : suppression de paliers (dropset) ou d'exercices (superset).
    @State private var isEditingList = false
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

    init(completion: SessionCompletion, suggestedExercises: [PlannedExercise], editedEntries: [PlannedSetEntry] = []) {
        self.completion = completion
        self.suggestedExercises = suggestedExercises
        self.editedEntries = editedEntries
        guard let first = editedEntries.first else { return }
        _technique = State(initialValue: first.technique)
        _sensation = State(initialValue: first.sensation)
        if first.technique == .superset {
            _supersetExercises = State(initialValue: editedEntries.map { ExerciseDraft(entry: $0) })
            // D'anciens supersets peuvent avoir un commentaire par série : aucun n'est perdu.
            _comment = State(initialValue: editedEntries.compactMap(\.comment).joined(separator: " · "))
            return
        }
        _muscleGroup = State(initialValue: first.muscleGroup)
        _exerciseName = State(initialValue: first.exerciseName)
        _resistanceMode = State(initialValue: first.resistanceMode)
        _bodyWeight = State(initialValue: first.bodyWeight.map { WeightFormat.string($0) } ?? "")
        _comment = State(initialValue: first.comment ?? "")
        _steps = State(initialValue: Self.dropSteps(from: editedEntries))
    }

    private static func dropSteps(from entries: [PlannedSetEntry]) -> [DropStep] {
        entries.map { DropStep(weight: $0.weight.map { WeightFormat.string($0) } ?? "", reps: String($0.reps)) }
    }

    private var isEditing: Bool { !editedEntries.isEmpty }
    private var isDropset: Bool { technique == .dropset }
    private var isSuperset: Bool { technique == .superset }

    private var techniqueNoun: String { isSuperset ? "superset" : "dropset" }

    private var latestBodyWeight: Double? {
        metricEntries.filter { $0.type == .poids }.sorted { $0.date > $1.date }.first?.value
    }

    private var defaultCoefficient: Double {
        coefficient(forExerciseNamed: exerciseName, muscleGroup: muscleGroup)
    }

    private func coefficient(forExerciseNamed name: String, muscleGroup: String?) -> Double {
        if let definition = definition(named: name, muscleGroup: muscleGroup) {
            return definition.tonnageCoefficient
        }
        return BodyweightCoefficients.defaultCoefficient(forExerciseNamed: name.isEmpty ? (muscleGroup ?? "") : name)
    }

    private var previousBlock: LoggedSetBlock? {
        let entries = allSetEntries
            .filter { $0.completion?.id == completion.id }
            .sorted { $0.date < $1.date }
        return LoggedSetBlock.build(from: entries).last { $0.technique == technique }
    }

    /// Au poids du corps, il n'y a pas de charge à baisser — le cas lesté → poids du corps se
    /// saisit en "Lesté" avec 0 kg au dernier palier.
    private var availableModes: [ResistanceMode] {
        isDropset ? ResistanceMode.allCases.filter { $0 != .poidsDuCorps } : ResistanceMode.allCases
    }

    private var selectedExerciseDefinition: ExerciseDefinition? {
        definition(named: exerciseName, muscleGroup: muscleGroup)
    }

    private func definition(named name: String, muscleGroup: String?) -> ExerciseDefinition? {
        exerciseLibrary.first { $0.name == name && $0.muscleGroup == muscleGroup }
    }

    private func exerciseNames(for muscleGroup: String?) -> [String] {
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
                            selection: $technique
                        )
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }

                    if let previousBlock {
                        previousBlockBanner(previousBlock)
                    }
                }

                if isSuperset {
                    supersetSections
                    Section {
                        sensationField
                    } header: { formSectionHeader("Ressenti") }
                    commentSection
                    deleteSection
                } else {
                    Section {
                        AppMenuField(
                            label: "Groupe musculaire",
                            options: MuscleGroupStyle.order.map { ($0, $0) },
                            selection: $muscleGroup,
                            required: true
                        )
                        .onChange(of: muscleGroup) { _, _ in
                            if !exerciseNames(for: muscleGroup).contains(exerciseName) { exerciseName = "" }
                        }

                        if muscleGroup != nil {
                            AppMenuField(
                                label: "Exercice",
                                options: exerciseNames(for: muscleGroup).map { ($0, $0) },
                                selection: Binding(
                                    get: { exerciseName.isEmpty ? nil : exerciseName },
                                    set: { exerciseName = $0 ?? "" }
                                ),
                                required: true
                            )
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
                                WeightRow(label: "Poids corps (kg)", binding: $bodyWeight)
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
                    }

                    if !exerciseName.isEmpty {
                        commentSection
                        deleteSection
                    }
                }
            }
            .navigationTitle(isEditing ? "Modifier le \(techniqueNoun)" : "Nouvelle série")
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
            // Mode édition natif, activé par « Modifier » : rond rouge à gauche de chaque ligne.
            .environment(\.editMode, .constant(isEditingList && (canRemoveSteps || canRemoveExercises) ? .active : .inactive))
            .onChange(of: technique) { _, _ in
                if !availableModes.contains(resistanceMode) { resistanceMode = .leste }
                isEditingList = false
                reusedFromPrevious = false
            }
            .onAppear {
                if bodyWeight.isEmpty { bodyWeight = latestBodyWeightText }
                for index in supersetExercises.indices where supersetExercises[index].bodyWeight.isEmpty {
                    supersetExercises[index].bodyWeight = latestBodyWeightText
                }
            }
        }
    }

    private var latestBodyWeightText: String {
        latestBodyWeight.map { String(format: "%.1f", $0) } ?? ""
    }

    private var commentSection: some View {
        Section {
            TextField("Optionnel", text: $comment, axis: .vertical)
        } header: { formSectionHeader("Commentaire") }
    }

    @ViewBuilder
    private var deleteSection: some View {
        if isEditing {
            Section {
                Button("Supprimer ce \(techniqueNoun)", role: .destructive) {
                    editedEntries.forEach { context.delete($0) }
                    toast.showDeleted("\(techniqueNoun.capitalized) supprimé", context: context)
                    dismiss()
                }
            }
        }
    }

    // MARK: - Exercices du superset

    /// Un superset garde au moins deux exercices : la suppression n'apparaît qu'à partir du troisième.
    private var canRemoveExercises: Bool { isSuperset && supersetExercises.count > 2 }

    @ViewBuilder
    private var supersetSections: some View {
        if isEditingList && canRemoveExercises {
            // iOS ne supprime que des lignes : en mode « Modifier », chaque exercice en devient une.
            Section {
                ForEach(supersetExercises) { draft in
                    let number = (supersetExercises.firstIndex { $0.id == draft.id } ?? 0) + 1
                    Text("\(number). \(draft.exerciseName.isEmpty ? "Exercice à choisir" : draft.exerciseName)")
                }
                .onDelete(perform: removeExercises)
            } header: {
                HStack {
                    formSectionHeader("Exercices")
                    Spacer()
                    editListButton
                }
            }
        } else {
            ForEach($supersetExercises) { $draft in
                let index = supersetExercises.firstIndex { $0.id == draft.id } ?? 0
                SupersetExerciseSection(
                    draft: $draft,
                    number: index + 1,
                    exerciseNames: exerciseNames(for:)
                ) {
                    if index == 0 && canRemoveExercises { editListButton }
                }
            }
            Section {
                addRowButton("Ajouter un exercice") {
                    supersetExercises.append(ExerciseDraft(bodyWeight: latestBodyWeightText))
                }
            }
        }
    }

    private func removeExercises(at offsets: IndexSet) {
        supersetExercises.remove(atOffsets: offsets)
        if supersetExercises.count <= 2 { isEditingList = false }
    }

    private var editListButton: some View {
        Button(isEditingList ? "OK" : "Modifier") {
            focusedField = nil
            withAnimation { isEditingList.toggle() }
        }
        .font(.app(size: 13, weight: .medium))
        .foregroundStyle(AppTheme.accent)
        .textCase(nil)
    }

    private func addRowButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .fontWeight(.medium)
                .foregroundStyle(AppTheme.accent)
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
        let noun = technique == .normal ? "la série précédente" : "le \(techniqueNoun) précédent"
        let summary = isSuperset
            ? block.entries.map(\.exerciseName).joined(separator: " + ")
            : "\(block.entries[0].exerciseName) · \(block.setChain)"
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
                        Text("(\(summary))")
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
                Label(technique == .normal ? "Repris de la série précédente" : "Repris du \(techniqueNoun) précédent", systemImage: "checkmark.circle.fill")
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

            addRowButton("Ajouter un palier") { addStep() }
        } header: {
            HStack {
                formSectionHeader("Paliers", required: true)
                Spacer()
                if canRemoveSteps { editListButton }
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
        if steps.count <= 2 { isEditingList = false }
    }

    private func addStep() {
        let step = DropStep()
        steps.append(step)
        // Le champ n'existe qu'après le rendu de la nouvelle ligne.
        Task { @MainActor in focusedField = .weight(step.id) }
    }

    private var canSave: Bool {
        if isSuperset { return supersetExercises.count >= 2 && supersetExercises.allSatisfy(\.isComplete) }
        guard !exerciseName.isEmpty else { return false }
        guard isDropset else { return Int(reps) != nil && requiredWeightsFilled }
        if resistanceMode == .leste && parseDecimal(bodyWeight) == nil { return false }
        return steps.count >= 2 && steps.allSatisfy { parseDecimal($0.weight) != nil && Int($0.reps) != nil }
    }

    @ViewBuilder
    private var weightFields: some View {
        switch resistanceMode {
        case .poidsLibre, .machine:
            WeightRow(label: "Poids (kg)", binding: $weight)
        case .poidsDuCorps:
            WeightRow(label: "Poids corps (kg)", binding: $bodyWeight,
                notes: [
                    latestBodyWeight != nil ? "Pré-rempli depuis ta dernière pesée" : nil,
                    "Coefficient tonnage : \(String(format: "%.2f", defaultCoefficient))"
                ].compactMap { $0 }
            )
        case .leste:
            WeightRow(label: "Poids corps (kg)", binding: $bodyWeight)
            WeightRow(label: "Lest ajouté (kg)", binding: $addedWeight,
                notes: ["Coefficient tonnage (poids total) : \(String(format: "%.2f", defaultCoefficient))"]
            )
        case .elastique:
            WeightRow(label: "Résistance (kg)", binding: $weight,
                notes: ["Indicatif, non utilisé dans les calculs de tonnage."]
            )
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
        if isSuperset {
            supersetExercises = block.entries.map { ExerciseDraft(entry: $0, fallbackBodyWeight: latestBodyWeightText) }
            sensation = entry.sensation
            isEditingList = false
            reusedFromPrevious = true
            return
        }
        muscleGroup = entry.muscleGroup
        exerciseName = entry.exerciseName
        resistanceMode = entry.resistanceMode
        sensation = entry.sensation
        bodyWeight = entry.bodyWeight.map { String(format: "%.1f", $0) } ?? bodyWeight
        if isDropset {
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
        supersetExercises = [ExerciseDraft(bodyWeight: latestBodyWeightText), ExerciseDraft(bodyWeight: latestBodyWeightText)]
        isEditingList = false
        sensation = .difficile
        reusedFromPrevious = false
    }

    private var usesBodyWeight: Bool { resistanceMode == .poidsDuCorps || resistanceMode == .leste }

    private func save() {
        guard canSave else { return }
        if isSuperset {
            saveSuperset()
        } else if isDropset {
            saveDropset()
        } else {
            guard let repsValue = Int(reps) else { return }
            insertEntry(date: .now, weight: weightValue, reps: repsValue, coefficient: usesBodyWeight ? defaultCoefficient : 1.0, note: comment, groupId: nil)
            toast.show("Série ajoutée")
        }
        dismiss()
    }

    private func saveSuperset() {
        let start = editedEntries.first?.date ?? .now
        let groupId = editedEntries.first?.groupId ?? UUID()
        editedEntries.forEach { context.delete($0) }
        for (index, draft) in supersetExercises.enumerated() {
            guard let repsValue = Int(draft.reps) else { continue }
            let entry = PlannedSetEntry(
                date: start.addingTimeInterval(TimeInterval(index)),
                exerciseName: draft.exerciseName,
                muscleGroup: draft.muscleGroup ?? "",
                resistanceMode: draft.resistanceMode,
                weight: draft.weightValue,
                bodyWeight: draft.usesBodyWeight ? parseDecimal(draft.bodyWeight) : nil,
                reps: repsValue,
                sensation: sensation,
                comment: index == 0 && !comment.isEmpty ? comment : nil,
                coefficient: draft.coefficient(default: coefficient(forExerciseNamed: draft.exerciseName, muscleGroup: draft.muscleGroup)),
                technique: .superset,
                groupId: groupId
            )
            entry.completion = completion
            context.insert(entry)
        }
        toast.show(isEditing ? "Superset modifié" : "Superset ajouté")
    }

    private func saveDropset() {
        let original = editedEntries.first
        let start = original?.date ?? .now
        let groupId = original?.groupId ?? UUID()
        // Le coefficient enregistré à l'époque est conservé tant que l'exercice ne change pas.
        let coefficient: Double
        if let original, original.exerciseName == exerciseName, original.resistanceMode == resistanceMode {
            coefficient = original.coefficient
        } else {
            coefficient = usesBodyWeight ? defaultCoefficient : 1.0
        }
        editedEntries.forEach { context.delete($0) }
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
