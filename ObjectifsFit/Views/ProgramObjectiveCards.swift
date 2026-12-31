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

    /// Avancement entre le départ (0) et la cible (1). Négatif quand la mesure va dans le sens
    /// inverse de la cible ; 0 tant qu'il n'y a pas de mesure. Nil sans départ ni cible exploitables.
    private var signedProgress: Double? {
        guard objective.mode == .progression, let start = objective.startValue,
              let target = objective.targetValue, target != start else { return nil }
        guard let current = latest?.value else { return 0 }
        return (current - start) / (target - start)
    }

    private var isGoingWrongWay: Bool {
        (signedProgress ?? 0) < 0
    }

    private func valueWithUnit(_ value: Double, showUnit: Bool = true) -> String {
        objective.unitLabel.isEmpty || !showUnit ? value.formatted() : "\(value.formatted()) \(objective.unitLabel)"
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
                            .foregroundStyle(isGoingWrongWay ? AppTheme.negativeText : AppTheme.textPrimary)
                        if !objective.unitLabel.isEmpty {
                            Text(objective.unitLabel)
                                .font(.app(size: 13))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        if isGoingWrongWay, let start = objective.startValue {
                            let gap = abs(latest.value - start)
                            Text("\(latest.value > start ? "↑" : "↓") \(gap.formatted()) depuis le départ")
                                .font(.app(size: 12))
                                .foregroundStyle(AppTheme.negativeText)
                                .padding(.leading, 4)
                        }
                    } else {
                        Text("Aucune mesure")
                            .font(.app(size: 15))
                            .foregroundStyle(AppTheme.textSecondary)
                            .padding(.vertical, 3)
                    }
                }
            }
            if let signedProgress {
                progressBar(signedProgress)
                    .padding(.top, 8)
            }
            footer
        }
    }

    /// La barre part du bord gauche (le départ) et avance vers la cible. Dans le mauvais sens, le
    /// départ se matérialise par un trait et une barre rouge recule à sa gauche.
    private func progressBar(_ value: Double) -> some View {
        let t = CGFloat(min(1, max(-1, value)))
        // Départ au bord gauche ; le trait n'apparaît que si on est plus loin de la cible qu'au départ.
        let tick: CGFloat = t < 0 ? 0.14 : 0
        return GeometryReader { geometry in
            let width = geometry.size.width
            let tickX = width * tick
            ZStack(alignment: .leading) {
                Capsule().fill(AppTheme.border.opacity(0.5)).frame(height: 6)
                if t > 0 {
                    Capsule().fill(AppTheme.progressFill)
                        .frame(width: max(6, (width - tickX) * t), height: 6)
                        .offset(x: tickX)
                } else if t < 0 {
                    Capsule().fill(AppTheme.negativeFill)
                        .frame(width: max(6, tickX * -t), height: 6)
                        .offset(x: tickX - max(6, tickX * -t))
                }
                if t < 0 {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(AppTheme.textPrimary)
                        .frame(width: 2, height: 14)
                        .offset(x: tickX - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 14)
    }

    @ViewBuilder
    private var footer: some View {
        let showStart = signedProgress != nil
        if showStart || targetText != nil {
            HStack {
                if showStart, let start = objective.startValue {
                    Label(valueWithUnit(start, showUnit: objective.unitLabel.count <= 4), systemImage: "flag.checkered")
                }
                Spacer(minLength: 8)
                if let target = objective.targetValue {
                    Label(
                        (objective.mode == .maintien ? "Maintien " : "") + valueWithUnit(target),
                        systemImage: "target"
                    )
                }
            }
            .font(.app(size: 12))
            .foregroundStyle(AppTheme.textSecondary)
            .padding(.top, 6)
        }
    }

    // MARK: Objectif oui / non

    private var outcomeContent: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                Text(objective.name)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                outcomeTag
            }
            Spacer(minLength: 8)
            if let date = objective.outcomeDate, objective.outcome != nil {
                Text(AppDateFormat.dayMonth.string(from: date))
                    .font(.app(size: 11))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            chevron
        }
    }

    /// À valider gris, Atteint vert, Pas atteint rouge doux.
    private var outcomeTag: some View {
        let (label, text, fill): (String, Color, Color) = {
            switch objective.outcome {
            case .atteint:
                return ("✓ Atteint", Color(light: "2F6B3B", dark: "9BD3A6"), Color(light: "E3F1E4", dark: "223A27"))
            case .nonAtteint:
                return ("Pas atteint", Color(light: "B8453A", dark: "F0988C"), Color(light: "F8E6E3", dark: "442724"))
            case nil:
                return ("À valider", Color(light: "6B6259", dark: "B5ADA3"), Color(light: "EDEAE5", dark: "33302C"))
            }
        }()
        return Text(label)
            .font(.app(size: 11, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(fill)
            .foregroundStyle(text)
            .clipShape(Capsule())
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

                if !entries.isEmpty {
                    Section {
                        NavigationLink {
                            MeasurementDetailView(type: type)
                        } label: {
                            HStack {
                                Text("Historique")
                                    .font(.app(size: 15))
                                Spacer()
                                Text("\(entries.count) mesure\(entries.count > 1 ? "s" : "")")
                                    .font(.app(size: 13))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                    }
                }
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
        .presentationDetents([.height(340), .large])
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
