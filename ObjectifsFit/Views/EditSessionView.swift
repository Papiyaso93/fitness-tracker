import SwiftUI
import SwiftData

/// Création ou édition d'une séance planifiée (titre, type, objectif, puis contenu selon le type).
struct EditSessionView: View {
    private let existingSession: CycleSession?
    private let cycle: Cycle?
    private let weekNumber: Int
    private let order: Int

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss

    @State private var weekday: Int
    @State private var title: String
    @State private var kind: SessionKind
    @State private var objective: PhysicalQuality?
    @State private var sessionDescription: String
    @State private var exerciseDrafts: [PlannedExerciseDraft]
    @State private var showingAddExercise = false

    /// Création d'une nouvelle séance.
    init(cycle: Cycle, weekNumber: Int, weekday: Int, order: Int) {
        self.existingSession = nil
        self.cycle = cycle
        self.weekNumber = weekNumber
        self.order = order
        _weekday = State(initialValue: weekday)
        _title = State(initialValue: "")
        _kind = State(initialValue: .musculation)
        _objective = State(initialValue: nil)
        _sessionDescription = State(initialValue: "")
        _exerciseDrafts = State(initialValue: [])
    }

    /// Édition d'une séance existante.
    init(session: CycleSession) {
        self.existingSession = session
        self.cycle = session.cycle
        self.weekNumber = session.weekNumber
        self.order = session.order
        _weekday = State(initialValue: session.weekday)
        _title = State(initialValue: session.title)
        _kind = State(initialValue: session.kind)
        _objective = State(initialValue: session.objective)
        _sessionDescription = State(initialValue: session.sessionDescription ?? "")
        _exerciseDrafts = State(initialValue: session.sortedExercises.map { exercise in
            var draft = PlannedExerciseDraft()
            draft.muscleGroup = exercise.muscleGroup
            draft.exerciseName = exercise.exerciseName
            draft.technique = exercise.technique
            draft.groupId = exercise.groupId
            draft.resistanceMode = exercise.resistanceMode
            draft.targetSets = String(exercise.targetSets)
            draft.targetWeight = exercise.targetWeight.map { WeightFormat.string($0) } ?? ""
            draft.isRepsRange = exercise.isRepsRange
            draft.targetRepsMin = String(exercise.targetRepsMin)
            draft.targetRepsMax = String(exercise.targetRepsMax)
            return draft
        })
    }

    private var draftBlocks: [PlannedBlock<PlannedExerciseDraft>] {
        PlannedBlock.build(from: exerciseDrafts)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && objective != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AppMenuField(
                        label: "Jour",
                        options: Weekday.ordered.map { ($0.weekday, $0.label) },
                        selection: $weekday,
                        required: true,
                        showsLabel: false
                    )
                } header: { formSectionHeader("Jour", required: true) }

                Section {
                    AppSegmentedControl(options: SessionKind.allCases.map { ($0, $0.rawValue) }, selection: $kind)
                        .listRowInsets(EdgeInsets())
                        .padding(4)
                } header: { formSectionHeader("Type", required: true) }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        fieldCaption("Titre", required: true)
                        TextField("Ex: Push, Plyo, Cardio seuil…", text: $title)
                    }
                }

                Section {
                    AppMenuField(
                        label: "Objectif",
                        placeholder: "Choisir un objectif",
                        options: PhysicalQuality.allCasesSortedAlphabetically.map { ($0, $0.rawValue) },
                        selection: $objective,
                        required: true,
                        showsLabel: false
                    )
                } header: { formSectionHeader("Objectif de la séance", required: true) }

                if kind == .autre {
                    Section {
                        TextField("Plan de la séance", text: $sessionDescription, axis: .vertical)
                    } header: { formSectionHeader("Plan de la séance") }
                } else {
                    Section {
                        ForEach(draftBlocks) { block in
                            HStack(alignment: .top, spacing: 10) {
                                PlannedBlockView(block: block)
                                Button {
                                    let ids = Set(block.items.map(\.id))
                                    exerciseDrafts.removeAll { ids.contains($0.id) }
                                } label: {
                                    Image(systemName: "trash").foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 6)
                        }
                        .onMove { source, destination in
                            var blocks = draftBlocks
                            blocks.move(fromOffsets: source, toOffset: destination)
                            exerciseDrafts = blocks.flatMap(\.items)
                        }
                        Button {
                            showingAddExercise = true
                        } label: {
                            HStack {
                                Image(systemName: "plus")
                                    .font(.app(size: 12, weight: .bold))
                                Text("Ajouter un exercice")
                                    .font(.app(size: 13, weight: .semibold))
                                Spacer()
                            }
                            .foregroundStyle(AppTheme.accent)
                        }
                        .buttonStyle(.plain)
                    } header: {
                        HStack {
                            formSectionHeader("Plan de la séance")
                            Spacer()
                            if draftBlocks.count > 1 {
                                EditButton()
                                    .font(.app(size: 12))
                                    .textCase(nil)
                            }
                        }
                    }
                }

                if existingSession != nil {
                    Section {
                        Button(role: .destructive) {
                            if let existingSession {
                                PlanRemoval.delete(existingSession, context: context)
                            }
                            toast.showDeleted("Séance supprimée", context: context)
                            dismiss()
                        } label: {
                            Text("Supprimer cette séance")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(existingSession == nil ? "Nouvelle séance" : "Modifier la séance")
            .navigationBarTitleDisplayMode(existingSession == nil ? .large : .inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existingSession == nil ? "Créer" : "Enregistrer") { save() }
                        .disabled(!canSave)
                }
            }
            .sheet(isPresented: $showingAddExercise) {
                AddPlannedExerciseView { drafts in
                    exerciseDrafts.append(contentsOf: drafts)
                }
            }
        }
    }

    private func save() {
        let session: CycleSession
        if let existingSession {
            session = existingSession
            session.title = title.trimmingCharacters(in: .whitespaces)
            session.kind = kind
            session.objective = objective
            session.sessionDescription = kind == .autre ? sessionDescription : nil
            for exercise in session.exercises {
                context.delete(exercise)
            }
        } else {
            session = CycleSession(
                weekNumber: weekNumber,
                weekday: weekday,
                title: title.trimmingCharacters(in: .whitespaces),
                kind: kind,
                objective: objective,
                sessionDescription: kind == .autre ? sessionDescription : nil,
                order: order
            )
            session.cycle = cycle
            context.insert(session)
        }

        if kind == .musculation {
            for (index, draft) in exerciseDrafts.enumerated() {
                let exercise = PlannedExercise(
                    muscleGroup: draft.muscleGroup,
                    exerciseName: draft.exerciseName,
                    technique: draft.technique,
                    resistanceMode: draft.resistanceMode,
                    targetSets: Int(draft.targetSets) ?? 0,
                    targetWeight: parseDecimal(draft.targetWeight),
                    isRepsRange: draft.isRepsRange,
                    targetRepsMin: Int(draft.targetRepsMin) ?? 0,
                    targetRepsMax: Int(draft.targetRepsMax) ?? (Int(draft.targetRepsMin) ?? 0),
                    order: index,
                    groupId: draft.groupId
                )
                exercise.session = session
                context.insert(exercise)
            }
        }

        toast.show(existingSession == nil ? "Séance planifiée" : "Séance modifiée")
        dismiss()
    }
}
