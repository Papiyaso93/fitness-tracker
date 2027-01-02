import SwiftUI
import SwiftData

/// Formulaire de création d'un cycle dans le nouveau constructeur de programme.
struct CreateCycleView: View {
    let program: TrainingProgram

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var startDate: Date = Calendar.current.startOfDay(for: .now)
    @State private var weekCount: Int = 4
    @State private var principales: Set<PhysicalQuality> = []
    @State private var secondaires: Set<PhysicalQuality> = []
    @State private var objectiveDrafts: [ObjectiveDraft] = []
    @State private var showingAddObjective = false
    @State private var jalons: [UUID: JalonInput] = [:]
    @Query(sort: \BodyMeasurementEntry.date, order: .reverse) private var measurements: [BodyMeasurementEntry]

    /// Un objectif du programme repris comme jalon : coché ou non, avec sa cible intermédiaire.
    private struct JalonInput {
        var included = false
        var target = ""
    }

    private var endDate: Date {
        Calendar.current.date(byAdding: .day, value: weekCount * 7, to: startDate) ?? startDate
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !principales.isEmpty && jalonsAreValid
    }

    /// Un jalon chiffré coché doit avoir une cible intermédiaire valide.
    private var jalonsAreValid: Bool {
        program.principalObjectives.allSatisfy { objective in
            guard let input = jalons[objective.id], input.included, isProgressionJalon(objective) else { return true }
            return Double(input.target.replacingOccurrences(of: ",", with: ".")) != nil
        }
    }

    private func isProgressionJalon(_ objective: ProgramObjective) -> Bool {
        objective.trackedMetric != nil && objective.mode == .progression && objective.targetValue != nil
    }

    private func latestValue(_ type: ObjectiveMetricType) -> Double? {
        measurements.first { $0.type == type }?.value
    }

    /// Séances du plan du programme que ce cycle va reprendre, et les semaines du plan concernées.
    private var adoption: (count: Int, firstWeek: Int, lastWeek: Int)? {
        let sessions = ProgramPlan.adoptableSessions(program: program, cycleStart: startDate, cycleEnd: endDate)
        guard !sessions.isEmpty else { return nil }
        let weeks = sessions.map(\.session.weekNumber)
        return (sessions.count, weeks.min() ?? 1, weeks.max() ?? 1)
    }

    /// Métriques déjà suivies par le programme — le cycle ne peut viser autre chose sans passer par "Autre".
    private var programMetrics: [ObjectiveMetricType] {
        let all = program.principalObjectives + program.secondaryObjectives
        var seen = Set<ObjectiveMetricType>()
        var result: [ObjectiveMetricType] = []
        for objective in all {
            if let type = objective.metricType, type != .autre, seen.insert(type).inserted {
                result.append(type)
            }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ex: Reprise, Affûtage", text: $name)
                } header: { formSectionHeader("Nom", required: true) }

                Section {
                    DatePicker(selection: $startDate, displayedComponents: .date) {
                        fieldLabel("Date de début")
                    }
                    durationRow
                } header: {
                    formSectionHeader("Période")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Se termine le \(formatted(endDate)).")
                        if let adoption {
                            let weeks = adoption.firstWeek == adoption.lastWeek
                                ? "la semaine \(adoption.firstWeek)"
                                : "les semaines \(adoption.firstWeek) à \(adoption.lastWeek)"
                            Text("Ce cycle reprend \(weeks) du plan du programme, avec \(adoption.count) séance\(adoption.count > 1 ? "s" : ""). Tu pourras les modifier depuis le cycle.")
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                    }
                }

                Section {
                    NavigationLink {
                        QualitySelectionView(title: "Axes du cycle", selection: $principales)
                    } label: {
                        qualitiesRow(principales)
                    }
                } header: {
                    formSectionHeader("Axes du cycle", required: true)
                } footer: {
                    Text("Un ou deux axes sur lesquels se concentrer pendant ce cycle.")
                }

                Section {
                    ForEach(program.principalObjectives) { objective in
                        jalonRow(objective)
                    }
                    ForEach(objectiveDrafts) { draft in
                        HStack {
                            objectiveDraftText(draft)
                            Spacer()
                            Button {
                                objectiveDrafts.removeAll { $0.id == draft.id }
                            } label: {
                                Image(systemName: "trash").foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    addObjectiveRow(label: "Autre objectif") { showingAddObjective = true }
                } header: {
                    formSectionHeader("Objectifs du cycle")
                } footer: {
                    Text("Choisis ce que ce cycle doit faire avancer, avec une cible intermédiaire.")
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Nouveau cycle")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer") { save() }
                        .disabled(!canSave)
                }
            }
            .sheet(isPresented: $showingAddObjective) {
                AddObjectiveDraftView(allowedMetrics: programMetrics.isEmpty ? nil : programMetrics) { draft in
                    objectiveDrafts.append(draft)
                }
            }
        }
    }

    /// Stepper custom aux couleurs de l'app — le `.tint()` sur le `Stepper` natif ne teinte pas les
    /// boutons +/- de façon fiable dans un `Form`. Facilement réversible : remplacer ce bloc par
    /// `Stepper("Durée : \(weekCount) semaine(s)", value: $weekCount, in: 1...12)` restaure le natif.
    private var durationRow: some View {
        HStack {
            Text("Durée : \(weekCount) semaine\(weekCount > 1 ? "s" : "")")
            Spacer()
            HStack(spacing: 0) {
                Button {
                    if weekCount > 1 { weekCount -= 1 }
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 36, height: 30)
                        .contentShape(Rectangle())
                }
                .disabled(weekCount <= 1)
                Divider().frame(height: 18)
                Button {
                    if weekCount < 12 { weekCount += 1 }
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 36, height: 30)
                        .contentShape(Rectangle())
                }
                .disabled(weekCount >= 12)
            }
            .font(.app(size: 14, weight: .semibold))
            .foregroundStyle(AppTheme.accent)
            .background(AppTheme.background)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .buttonStyle(.plain)
        }
    }

    private func summaryLabel(_ selection: Set<PhysicalQuality>) -> String {
        selection.isEmpty ? "Aucune" : selection.map(\.rawValue).joined(separator: ", ")
    }

    /// Une pastille par qualité (avec retour à la ligne), plutôt qu'une phrase concaténée qui wrap
    /// au milieu d'un mot dès qu'il y en a plusieurs.
    private func qualitiesRow(_ selection: Set<PhysicalQuality>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if selection.isEmpty {
                Text("Aucune")
                    .foregroundStyle(AppTheme.placeholder)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(sortedQualities(selection), id: \.self) { quality in
                        Text(quality.rawValue)
                            .font(.app(size: 12, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(AppTheme.accent.opacity(0.1))
                            .foregroundStyle(AppTheme.coralText)
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sortedQualities(_ selection: Set<PhysicalQuality>) -> [PhysicalQuality] {
        selection.sorted { $0.rawValue < $1.rawValue }
    }

    /// Ligne "Ajouter…" affichée tant qu'aucun objectif n'existe — une fois le premier ajouté,
    /// l'ajout suivant se fait via le "+" du header de Section, même pattern que Nouveau programme.
    private func addObjectiveRow(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: "plus")
                    .font(.app(size: 12, weight: .bold))
                Text(label)
                    .font(.app(size: 13, weight: .semibold))
                Spacer()
            }
            .foregroundStyle(AppTheme.accent)
        }
        .buttonStyle(.plain)
    }

    private func sectionHeaderWithAdd(_ title: String, isEmpty: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            formSectionHeader(title)
            Spacer()
            if !isEmpty {
                Button(action: action) {
                    AddPill(filled: false)
                }
            }
        }
        .padding(.bottom, 6)
    }

    private func objectiveDraftText(_ draft: ObjectiveDraft) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(draft.name)
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
            if let progressionText = draft.progressionText {
                Text(progressionText)
                    .font(.app(size: 13))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private func jalonRow(_ objective: ProgramObjective) -> some View {
        let input = jalons[objective.id] ?? JalonInput()
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { input.included },
                set: { jalons[objective.id, default: JalonInput()].included = $0 }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(objective.name)
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    if let compact = objective.compactValue {
                        Text("Programme : \(compact)")
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }
            }
            if input.included, isProgressionJalon(objective), let type = objective.trackedMetric {
                HStack {
                    Text("Départ")
                        .foregroundStyle(AppTheme.textSecondary)
                    Text((latestValue(type) ?? objective.startValue).map { $0.formatted() } ?? "?")
                    Spacer()
                    Text("Cible du cycle")
                        .foregroundStyle(AppTheme.textSecondary)
                    TextField("0", text: Binding(
                        get: { input.target },
                        set: { jalons[objective.id, default: JalonInput()].target = $0 }
                    ))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
                }
                .font(.app(size: 13))
            }
        }
        .padding(.vertical, 2)
    }

    private func save() {
        let cycle = Cycle(
            name: name.trimmingCharacters(in: .whitespaces),
            startDate: startDate,
            endDate: endDate,
            type: .standard,
            isActive: false,
            program: program,
            objectifsPrincipaux: Array(principales),
            objectifsSecondaires: Array(secondaires)
        )
        context.insert(cycle)

        var order = 0
        for programObjective in program.principalObjectives {
            guard let input = jalons[programObjective.id], input.included else { continue }
            let jalon: ProgramObjective
            if isProgressionJalon(programObjective), let type = programObjective.trackedMetric,
               let target = Double(input.target.replacingOccurrences(of: ",", with: ".")) {
                jalon = ProgramObjective(
                    category: .principal,
                    isMeasurable: true,
                    metricType: type,
                    mode: .progression,
                    startValue: latestValue(type) ?? programObjective.startValue,
                    targetValue: target,
                    order: order
                )
            } else {
                // Objectif oui / non, maintien ou mesure non suivie : repris tel quel.
                jalon = ProgramObjective(
                    category: .principal,
                    isMeasurable: programObjective.isMeasurable,
                    freeText: programObjective.freeText,
                    metricType: programObjective.metricType,
                    customMetricName: programObjective.customMetricName,
                    customUnit: programObjective.customUnit,
                    mode: programObjective.mode,
                    startValue: programObjective.startValue,
                    targetValue: programObjective.targetValue,
                    order: order
                )
            }
            jalon.cycle = cycle
            context.insert(jalon)
            order += 1
        }

        for draft in objectiveDrafts {
            let index = order
            order += 1
            let objective = ProgramObjective(
                category: .principal,
                isMeasurable: draft.isMeasurable,
                freeText: draft.isMeasurable ? nil : draft.freeText,
                metricType: draft.isMeasurable ? draft.metricType : nil,
                customMetricName: draft.customMetricName,
                customUnit: draft.customUnit,
                mode: draft.isMeasurable ? draft.mode : nil,
                startValue: draft.isMeasurable && draft.mode == .progression ? Double(draft.startValue) : nil,
                targetValue: draft.isMeasurable ? Double(draft.targetValue) : nil,
                order: index
            )
            objective.cycle = cycle
            context.insert(objective)
        }

        let adopted = ProgramPlan.adopt(into: cycle, program: program)
        toast.show(adopted > 0 ? "Cycle créé · \(adopted) séance\(adopted > 1 ? "s" : "") reprise\(adopted > 1 ? "s" : "") du plan" : "Cycle créé")
        dismiss()
    }

    private func formatted(_ date: Date) -> String {
        AppDateFormat.dayMonthYear.string(from: date)
    }
}
