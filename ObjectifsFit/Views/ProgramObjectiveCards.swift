import SwiftUI
import SwiftData

/// Carte d'un objectif principal sur la fiche programme. Chiffré : valeur actuelle (dernière
/// mesure de l'historique), date de mesure, barre de progression et cible. Oui / non : état de la
/// réponse. Toute la carte est cliquable pour saisir une mesure ou répondre.
struct ObjectiveCardView: View {
    let objective: ProgramObjective

    @Query(sort: \BodyMeasurementEntry.date, order: .reverse) private var allEntries: [BodyMeasurementEntry]
    @State private var showingSheet = false

    private var latest: BodyMeasurementEntry? {
        guard let type = objective.trackedMetric else { return nil }
        return allEntries.first { $0.type == type }
    }

    private var isInteractive: Bool {
        !objective.isMeasurable || objective.trackedMetric != nil
    }

    var body: some View {
        Group {
            if isInteractive {
                Button { showingSheet = true } label: { card }
                    .buttonStyle(.plain)
            } else {
                card
            }
        }
        .sheet(isPresented: $showingSheet) {
            if let type = objective.trackedMetric {
                ObjectiveMeasureSheet(title: objective.name, type: type, targetText: targetText)
            } else {
                ObjectiveOutcomeSheet(objective: objective)
            }
        }
    }

    private var card: some View {
        AppCard {
            if objective.isMeasurable {
                measuredContent
            } else {
                outcomeContent
            }
        }
    }

    // MARK: Objectif chiffré

    private var targetText: String? {
        guard objective.isMeasurable, let target = objective.targetValue else { return nil }
        let unit = objective.unitLabel.isEmpty ? "" : " \(objective.unitLabel)"
        return (objective.mode == .maintien ? "Maintien " : "Cible ") + target.formatted() + unit
    }

    private var progress: Double? {
        guard objective.mode == .progression, let start = objective.startValue,
              let target = objective.targetValue, target != start else { return nil }
        guard let current = latest?.value else { return 0 }
        return min(1, max(0, (current - start) / (target - start)))
    }

    private var measuredContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(objective.name)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if let latest {
                    Text(AppDateFormat.dayMonth.string(from: latest.date))
                        .font(.app(size: 11))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                if isInteractive { chevron }
            }
            if objective.trackedMetric != nil {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let latest {
                        Text(latest.value.formatted())
                            .font(.app(size: 24, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                        if !objective.unitLabel.isEmpty {
                            Text(objective.unitLabel)
                                .font(.app(size: 13))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                    } else {
                        Text("Aucune mesure")
                            .font(.app(size: 15))
                            .foregroundStyle(AppTheme.textSecondary)
                            .padding(.vertical, 3)
                    }
                }
            }
            if let progress {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(AppTheme.border.opacity(0.5))
                        Capsule().fill(AppTheme.progressFill).frame(width: geometry.size.width * progress)
                    }
                }
                .frame(height: 6)
                .padding(.top, 6)
            }
            if let targetText {
                Text(targetText)
                    .font(.app(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: progress == nil ? .leading : .trailing)
                    .padding(.top, progress == nil ? 0 : 2)
            }
        }
    }

    // MARK: Objectif oui / non

    private var outcomeContent: some View {
        HStack(spacing: 8) {
            Text(objective.name)
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
            Spacer(minLength: 8)
            outcomeLabel
            chevron
        }
    }

    @ViewBuilder
    private var outcomeLabel: some View {
        switch objective.outcome {
        case .atteint:
            Text(outcomeText("✓ Atteint"))
                .font(.app(size: 12, weight: .medium))
                .foregroundStyle(AppTheme.progressFill)
        case .nonAtteint:
            Text(outcomeText("Pas atteint"))
                .font(.app(size: 12, weight: .medium))
                .foregroundStyle(AppTheme.textSecondary)
        case nil:
            Text("À valider")
                .font(.app(size: 12))
                .foregroundStyle(AppTheme.textSecondary)
        }
    }

    private func outcomeText(_ label: String) -> String {
        guard let date = objective.outcomeDate else { return label }
        return "\(label) · \(AppDateFormat.dayMonth.string(from: date))"
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.app(size: 11, weight: .semibold))
            .foregroundStyle(AppTheme.textSecondary.opacity(0.6))
    }
}

/// Tuile d'un indicateur : dernière valeur et évolution depuis la mesure précédente, sans cible.
struct IndicatorTileView: View {
    let objective: ProgramObjective

    @Query(sort: \BodyMeasurementEntry.date, order: .reverse) private var allEntries: [BodyMeasurementEntry]
    @State private var showingSheet = false

    private var entries: [BodyMeasurementEntry] {
        guard let type = objective.trackedMetric else { return [] }
        return allEntries.filter { $0.type == type }
    }

    var body: some View {
        if let type = objective.trackedMetric {
            Button { showingSheet = true } label: { tile }
                .buttonStyle(.plain)
                .sheet(isPresented: $showingSheet) {
                    ObjectiveMeasureSheet(title: objective.name, type: type, targetText: nil)
                }
        } else {
            tile
        }
    }

    private var tile: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(objective.name)
                .font(.app(size: 12))
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if objective.trackedMetric != nil {
                if let latest = entries.first {
                    Text(latest.value.formatted() + (objective.unitLabel.isEmpty ? "" : " \(objective.unitLabel)"))
                        .font(.app(size: 17, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    if entries.count > 1 {
                        let delta = latest.value - entries[1].value
                        Text(deltaText(delta))
                            .font(.app(size: 11))
                            .foregroundStyle(AppTheme.textSecondary)
                    } else {
                        Text("1 seule mesure")
                            .font(.app(size: 11))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                } else {
                    Text("—")
                        .font(.app(size: 17, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("Aucune mesure")
                        .font(.app(size: 11))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border, lineWidth: 0.5))
    }

    private func deltaText(_ delta: Double) -> String {
        if delta == 0 { return "stable" }
        return (delta > 0 ? "↑ " : "↓ ") + abs(delta).formatted()
    }
}

/// Feuille ouverte au clic sur un objectif chiffré ou un indicateur : saisie d'une mesure puis
/// historique de cette mesure.
struct ObjectiveMeasureSheet: View {
    let title: String
    let type: ObjectiveMetricType
    let targetText: String?

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BodyMeasurementEntry.date, order: .reverse) private var allEntries: [BodyMeasurementEntry]

    @State private var date = Calendar.current.startOfDay(for: .now)
    @State private var valueText = ""

    private var entries: [BodyMeasurementEntry] {
        allEntries.filter { $0.type == type }
    }

    private var parsedValue: Double? {
        Double(valueText.replacingOccurrences(of: ",", with: "."))
    }

    private var unitSuffix: String {
        type.unit.isEmpty ? "" : " (\(type.unit))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent {
                        TextField("0", text: $valueText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        fieldLabel("Valeur\(unitSuffix)", required: true)
                    }
                    DatePicker(selection: $date, in: ...Date.now, displayedComponents: .date) {
                        fieldLabel("Date")
                    }
                } header: {
                    formSectionHeader(targetText.map { "Nouvelle mesure · \($0)" } ?? "Nouvelle mesure")
                }

                Section {
                    if entries.isEmpty {
                        Text("Aucune mesure enregistrée pour l'instant.")
                            .font(.app(size: 13))
                            .foregroundStyle(AppTheme.textSecondary)
                    } else {
                        ForEach(entries.prefix(8)) { entry in
                            HStack {
                                Text(AppDateFormat.dayFullMonth.string(from: entry.date))
                                    .font(.app(size: 14))
                                Spacer()
                                Text(entry.value.formatted() + (type.unit.isEmpty ? "" : " \(type.unit)"))
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                    }
                } header: { formSectionHeader("Historique") }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") { save() }
                        .disabled(parsedValue == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let value = parsedValue else { return }
        context.insert(BodyMeasurementEntry(type: type, value: value, date: date))
        toast.show("Mesure ajoutée")
        dismiss()
    }
}

/// Feuille ouverte au clic sur un objectif oui / non : Atteint, Pas atteint ou Pas encore.
struct ObjectiveOutcomeSheet: View {
    @Bindable var objective: ProgramObjective
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(objective.name)
                .font(.app(size: 17, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
                .padding(.bottom, 4)
            option("Atteint", value: .atteint)
            option("Pas atteint", value: .nonAtteint)
            option("Pas encore", value: nil)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.background)
        .presentationDetents([.height(330)])
        .presentationDragIndicator(.visible)
    }

    private func option(_ label: String, value: ObjectiveOutcome?) -> some View {
        let selected = objective.outcome == value
        return Button {
            objective.setOutcome(value)
            dismiss()
        } label: {
            HStack {
                Text(label)
                    .font(.app(size: 15, weight: selected ? .semibold : .regular))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}
