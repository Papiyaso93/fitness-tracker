import SwiftUI
import SwiftData

struct HomeView: View {
    @Query private var allCycles: [Cycle]
    @Query private var allSessions: [CycleSession]
    @Query private var allPrograms: [TrainingProgram]
    @Query(sort: \TransitLog.dateTime, order: .reverse) private var transitLogs: [TransitLog]
    @Query(sort: \MealLog.dateTime, order: .reverse) private var meals: [MealLog]
    @Query private var sleepLogs: [SleepLog]
    @Query private var measurements: [BodyMeasurementEntry]
    @Query private var weeklyCheckIns: [WeeklyCheckIn]
    @Query private var allObjectives: [ProgramObjective]
    @Environment(ToastCenter.self) private var toast

    @State private var showingMealSheet = false
    @State private var showingTransitSheet = false
    @State private var showingSleepSheet: SleepMoment?
    @State private var showingDatePicker = false
    @State private var showingAddMenu = false
    @State private var showingAddAdHocSession = false
    @State private var showingCreateProgram = false
    @State private var showingAddMeasurement = false
    @State private var showingWeeklyCheckInEntry = false
    @State private var createdAdHocSession: CycleSession?
    @State private var selectedDate = Calendar.current.startOfDay(for: .now)
    /// Non persisté : le contenu du transit redevient masqué à chaque relance de l'app, données
    /// sensibles à ne jamais exposer par défaut (ex: si on montre l'app à quelqu'un).
    @State private var transitRevealed = false

    private var isToday: Bool { Calendar.current.isDateInToday(selectedDate) }
    private var isFuture: Bool { selectedDate > Calendar.current.startOfDay(for: .now) }

    /// Le programme dont la période couvre le jour affiché (sans date = toujours actif).
    private var activeProgram: TrainingProgram? {
        allPrograms.first { covers($0, date: selectedDate) }
    }

    private func covers(_ program: TrainingProgram, date: Date) -> Bool {
        switch (program.startDate, program.endDate) {
        case let (start?, end?): return start.isOnOrBefore(date) && date.isOnOrBefore(end)
        case let (start?, nil): return start.isOnOrBefore(date)
        case let (nil, end?): return date.isOnOrBefore(end)
        case (nil, nil): return true
        }
    }

    /// Le cycle du programme actif dont la période couvre le jour affiché.
    private var activeCycle: Cycle? {
        coveringCycles.first { !$0.isProgramPlan } ?? coveringCycles.first
    }

    /// Tous les cycles du programme actif dont la période couvre le jour affiché (un vrai cycle et,
    /// possiblement, le plan du programme).
    private var coveringCycles: [Cycle] {
        guard let activeProgram else { return [] }
        return allCycles.filter {
            $0.program?.id == activeProgram.id && $0.startDate.isOnOrBefore(selectedDate) && selectedDate.isOnOrBefore($0.endDate)
        }
    }

    /// Le prochain cycle du programme actif (après le jour affiché), s'il y en a un.
    private func upcomingCycle(in program: TrainingProgram) -> Cycle? {
        allCycles
            .filter { $0.program?.id == program.id && $0.startDate.isStrictlyAfter(selectedDate) }
            .sorted { $0.startDate < $1.startDate }
            .first
    }

    private var weekNumber: Int {
        guard let cycle = activeCycle else { return 1 }
        return cycle.weekNumber(for: selectedDate)
    }

    private var weekday: Int {
        Calendar.current.component(.weekday, from: selectedDate)
    }

    private var daySessions: [CycleSession] {
        var sessions = allSessions.filter {
            $0.cycle == nil && $0.isAdHoc && $0.adHocDate.map { Calendar.current.isDate($0, inSameDayAs: selectedDate) } == true
        }
        for cycle in coveringCycles {
            let week = cycle.weekNumber(for: selectedDate)
            sessions += allSessions.filter { $0.cycle?.id == cycle.id && $0.weekNumber == week && $0.weekday == weekday }
        }
        return sessions.sorted { $0.order < $1.order }
    }

    private var dayMeals: [MealLog] {
        meals.filter { Calendar.current.isDate($0.dateTime, inSameDayAs: selectedDate) }
    }

    private var dayTransitLogs: [TransitLog] {
        transitLogs.filter { Calendar.current.isDate($0.dateTime, inSameDayAs: selectedDate) }
    }

    /// Mesures du jour affiché seulement — contrairement à Sommeil/Repas/Transit, une mesure n'a
    /// pas vocation à être renseignée tous les jours, donc pas de "dernière valeur connue" qui
    /// traînerait sur tous les jours suivants : on ne montre la carte que le jour où elle a été
    /// prise, triée dans l'ordre `ObjectiveMetricType.allCases` pour un ordre stable.
    private var dayMeasurements: [BodyMeasurementEntry] {
        measurements
            .filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
            .sorted {
                (ObjectiveMetricType.allCases.firstIndex(of: $0.type) ?? 0) < (ObjectiveMetricType.allCases.firstIndex(of: $1.type) ?? 0)
            }
    }

    /// La mesure du même type juste avant celle-ci (peu importe le jour) — sert à afficher la
    /// variation ("-2kg vs il y a 3j") plutôt qu'une valeur brute isolée.
    private func previousMeasurement(before entry: BodyMeasurementEntry) -> BodyMeasurementEntry? {
        measurements
            .filter { $0.type == entry.type && $0.date < entry.date }
            .max { $0.date < $1.date }
    }

    private func matchingObjective(for type: ObjectiveMetricType) -> ProgramObjective? {
        allObjectives.first { $0.isMeasurable && $0.metricType == type && $0.targetValue != nil }
    }

    private func measurementBadge(_ type: ObjectiveMetricType) -> String {
        switch type {
        case .poids: return "kg"
        case .masseGrasse: return "%"
        case .vo2max: return "vo2"
        case .nombreDePas: return "pas"
        case .autre: return "?"
        default: return "cm"
        }
    }

    /// Dimanche de la semaine contenant `selectedDate` — clé utilisée pour retrouver/créer le
    /// `WeeklyCheckIn` de la semaine en cours (convention `Calendar` 1=dimanche, cf. `Weekday`).
    private var currentWeekSunday: Date {
        let start = Calendar.current.startOfDay(for: selectedDate)
        let weekdayOffset = Calendar.current.component(.weekday, from: start) - 1
        return Calendar.current.date(byAdding: .day, value: -weekdayOffset, to: start) ?? start
    }

    private var existingWeeklyCheckIn: WeeklyCheckIn? {
        weeklyCheckIns.first { Calendar.current.isDate($0.weekDate, inSameDayAs: currentWeekSunday) }
    }

    private var daySleepLog: SleepLog? {
        sleepLogs.first { Calendar.current.isDate($0.day, inSameDayAs: selectedDate) }
    }

    private var previousDaySleepLog: SleepLog? {
        guard let previousDay = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) else { return nil }
        return sleepLogs.first { Calendar.current.isDate($0.day, inSameDayAs: previousDay) }
    }

    /// Nuit = coucher de la veille → réveil du jour affiché. Pas de badge si le coucher de la
    /// veille n'a pas été renseigné : rien à calculer, on n'affiche pas de placeholder.
    private var sleepDurationLabel: String? {
        guard let bedTime = previousDaySleepLog?.bedTime, let wakeTime = daySleepLog?.wakeTime else { return nil }
        let minutesTotal = Int(wakeTime.timeIntervalSince(bedTime) / 60)
        guard minutesTotal > 0 else { return nil }
        return "\(minutesTotal / 60)h\(String(format: "%02d", minutesTotal % 60)) de sommeil"
    }

    /// Le prochain programme à venir après le jour affiché — utilisé seulement quand aucun
    /// programme n'est actif ce jour-là.
    private var upcomingProgram: TrainingProgram? {
        allPrograms
            .filter { ($0.startDate ?? .distantPast).isStrictlyAfter(selectedDate) }
            .sorted { ($0.startDate ?? .distantFuture) < ($1.startDate ?? .distantFuture) }
            .first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    dayNavigator

                    if let activeProgram {
                        if let cycle = activeCycle {
                            activeCycleCard(cycle)
                        } else {
                            programActiveNoCycleCard(activeProgram, upcomingCycle: upcomingCycle(in: activeProgram))
                        }
                    } else if let upcoming = upcomingProgram {
                        upcomingProgramCard(upcoming)
                    } else {
                        noProgramCard
                    }

                    weeklyCheckInSection

                    SectionGroup {
                        SectionLabel(text: "Séance du jour")
                        sessionSummaryCard
                    }

                    // Les sections de suivi n'apparaissent que si le jour affiché a une saisie :
                    // l'ajout passe par le bouton « + » flottant.
                    if daySleepLog?.wakeTime != nil || daySleepLog?.bedTime != nil {
                        SectionGroup {
                            SectionLabel(text: "Sommeil")
                            sleepCard
                        }
                    }

                    if !dayMeals.isEmpty {
                        SectionGroup {
                            SectionLabel(text: "Repas")
                            mealCard
                        }
                    }

                    if !dayTransitLogs.isEmpty {
                        SectionGroup {
                            transitSectionHeader
                            transitCard
                        }
                    }

                    if !dayMeasurements.isEmpty {
                        SectionGroup {
                            SectionLabel(text: "Mesures")
                            measurementCard
                        }
                    }
                }
                .padding(16)
                // Laisse défiler le dernier élément au-dessus du bouton « + ».
                .padding(.bottom, 80)
            }
            .background(AppTheme.background)
            .overlay { addMenuOverlay }
            .onDisappear { showingAddMenu = false }
            .navigationTitle("Accueil")
            .sheet(isPresented: $showingMealSheet) { MealEntryView() }
            .sheet(isPresented: $showingTransitSheet) { TransitEntryView() }
            .sheet(item: $showingSleepSheet) { moment in
                SleepEntryView(day: selectedDate, moment: moment)
            }
            .sheet(isPresented: $showingAddAdHocSession) {
                AddAdHocSessionView(cycle: activeCycle, date: selectedDate) { session in
                    createdAdHocSession = session
                }
            }
            .navigationDestination(item: $createdAdHocSession) { session in
                LogCycleSessionView(session: session)
            }
            .sheet(isPresented: $showingCreateProgram) {
                CreateProgramView()
            }
            .sheet(isPresented: $showingAddMeasurement) {
                AddBodyMeasurementView()
            }
            .sheet(isPresented: $showingWeeklyCheckInEntry) {
                WeeklyCheckInEntryView(weekDate: currentWeekSunday)
            }
            .sheet(isPresented: $showingDatePicker) {
                NavigationStack {
                    DatePicker(
                        "Date",
                        selection: Binding(
                            get: { selectedDate },
                            set: { newValue in
                                selectedDate = Calendar.current.startOfDay(for: newValue)
                                showingDatePicker = false
                            }
                        ),
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .tint(AppTheme.accent)
                    .padding()
                    .navigationTitle("Choisir une date")
                    .navigationBarTitleDisplayMode(.inline)
                    .presentationDetents([.medium])
                }
            }
        }
    }

    /// Flèches aux deux bords, loin de la date : on ne doit pas ouvrir le calendrier en visant une
    /// flèche.
    private var dayNavigator: some View {
        HStack {
            dayArrow("chevron.left", label: "Jour précédent", offset: -1)
            Spacer()
            Button {
                showingDatePicker = true
            } label: {
                HStack(spacing: 5) {
                    Text(dayLabel)
                        .font(.app(size: 14, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.app(size: 10, weight: .semibold))
                }
                .foregroundStyle(AppTheme.textSecondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer()
            dayArrow("chevron.right", label: "Jour suivant", offset: 1)
        }
    }

    private func dayArrow(_ icon: String, label: String, offset: Int) -> some View {
        Button {
            selectedDate = Calendar.current.date(byAdding: .day, value: offset, to: selectedDate) ?? selectedDate
        } label: {
            Image(systemName: icon)
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(AppTheme.accent)
                .frame(width: 44, height: 44)
                .background(AppTheme.surface)
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var dayLabel: String {
        if isToday { return "Aujourd'hui" }
        return AppDateFormat.weekdayDayMonth.string(from: selectedDate).capitalized
    }

    private var noProgramCard: some View {
        AppCard {
            VStack(spacing: 12) {
                ZStack {
                    Circle().fill(AppTheme.border.opacity(0.5)).frame(width: 40, height: 40)
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(.app(size: 16))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                VStack(spacing: 4) {
                    Text("Aucun programme en cours")
                        .font(.app(size: 14, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("Crée un programme pour planifier tes séances et suivre tes objectifs.")
                        .font(.app(size: 13))
                        .foregroundStyle(AppTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                Button {
                    showingCreateProgram = true
                } label: {
                    Text("Créer un programme")
                        .compactAccentButtonStyle()
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
    }

    private func upcomingProgramCard(_ program: TrainingProgram) -> some View {
        AppCard {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(AppTheme.border.opacity(0.5)).frame(width: 36, height: 36)
                    Image(systemName: "clock")
                        .font(.app(size: 14))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pas de programme en cours")
                        .font(.app(size: 14, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                    if let startDate = program.startDate {
                        Text("« \(program.title) » commence le \(formatted(startDate))")
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func formatted(_ date: Date) -> String {
        AppDateFormat.dayFullMonth.string(from: date)
    }

    private func programActiveNoCycleCard(_ program: TrainingProgram, upcomingCycle: Cycle?) -> some View {
        AppCard {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle().fill(AppTheme.accent.opacity(0.12)).frame(width: 36, height: 36)
                    Image(systemName: "calendar")
                        .font(.app(size: 14))
                        .foregroundStyle(AppTheme.accent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(program.title)
                            .font(.app(size: 14, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("— en cours")
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    if let upcomingCycle {
                        Text("Prochain cycle « \(upcomingCycle.name) » le \(formatted(upcomingCycle.startDate))")
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    } else {
                        Text("Aucun cycle configuré pour ce programme.")
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                        NavigationLink {
                            ProgramDetailView(program: program)
                        } label: {
                            Text("Ajouter un cycle")
                                .compactAccentButtonStyle(fontSize: 13, verticalPadding: 7, horizontalPadding: 14)
                        }
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func activeCycleCard(_ cycle: Cycle) -> some View {
        NavigationLink {
            CyclePlanningView(cycle: cycle)
        } label: {
            AppCard {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar")
                            .font(.app(size: 14))
                            .foregroundStyle(AppTheme.accent)
                        Text(cycle.name)
                            .font(.app(size: 14, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    Spacer()
                    cycleStatusTag(cycle.status)
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(AppTheme.border.opacity(0.5)).frame(height: 5)
                        Capsule().fill(AppTheme.accent).frame(width: geometry.size.width * cycleProgress(cycle), height: 5)
                    }
                }
                .frame(height: 5)
                HStack {
                    Text("Semaine \(weekNumber) / \(cycle.weekCount)")
                        .font(.app(size: 12))
                        .foregroundStyle(AppTheme.textSecondary)
                    Spacer()
                    if !cycle.objectifsPrincipaux.isEmpty {
                        Text(cycle.objectifsPrincipaux.map(\.rawValue).joined(separator: ", "))
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func cycleProgress(_ cycle: Cycle) -> Double {
        guard cycle.weekCount > 0 else { return 0 }
        return min(1, max(0, Double(weekNumber) / Double(cycle.weekCount)))
    }

    private func cycleStatusTag(_ status: ProgramStatus) -> some View {
        let color: Color = {
            switch status {
            case .aVenir: return AppTheme.textSecondary
            case .enCours: return AppTheme.accent
            case .termine: return AppTheme.secondary
            }
        }()
        return Text(status.rawValue)
            .font(.app(size: 11, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    @ViewBuilder
    private var sessionSummaryCard: some View {
        if daySessions.isEmpty {
            if activeCycle != nil {
                VStack(spacing: 8) {
                    Text("Pas de séance prévue. Repose-toi.")
                        .font(.app(size: 15))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                AppCard {
                    Text("Aucune séance")
                        .font(.app(size: 14))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
        } else {
            VStack(spacing: 10) {
                ForEach(daySessions) { session in
                    sessionCard(session)
                }
            }
        }
    }

    private func sessionCard(_ session: CycleSession) -> some View {
        NavigationLink {
            LogCycleSessionView(session: session)
        } label: {
            AppCard {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(summary(for: session))
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                        Text(session.title)
                            .font(AppTheme.Font.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        statusTag(for: session)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "3 exercices · Hypertrophie"
    private func summary(for session: CycleSession) -> String {
        var parts: [String] = [session.kind.rawValue]
        if let objective = session.objective {
            parts.append(objective.rawValue)
        }
        return parts.joined(separator: " · ")
    }

    private enum TagColor { case success, warning, danger, neutral, accentTag, pro }

    @ViewBuilder
    private func statusTag(for session: CycleSession) -> some View {
        if let completion = session.completion {
            HStack(spacing: 6) {
                if completion.endTime != nil {
                    tag("Terminée", color: .success)
                    if completion.isAdapted {
                        tag("Séance adaptée", color: .warning)
                    }
                } else if completion.startTime != nil {
                    tag("En cours", color: .accentTag)
                }
                if session.isAdHoc {
                    tag("Hors programme", color: .pro)
                }
            }
        } else {
            HStack(spacing: 6) {
                if isFuture {
                    tag("À venir", color: .neutral)
                } else {
                    tag(isToday ? "À faire" : "Manquée", color: isToday ? .neutral : .danger)
                }
                if session.isAdHoc {
                    tag("Hors programme", color: .pro)
                }
            }
        }
    }

    private func tag(_ text: String, color: TagColor) -> some View {
        let (bg, fg): (Color, Color) = {
            switch color {
            case .success: return (AppTheme.secondary.opacity(0.15), AppTheme.secondary)
            case .warning: return (Color.yellow.opacity(0.2), AppTheme.yellowText)
            case .danger: return (Color.red.opacity(0.15), Color.red.opacity(0.9))
            case .neutral: return (AppTheme.border.opacity(0.5), AppTheme.textSecondary)
            case .accentTag: return (AppTheme.accent.opacity(0.15), AppTheme.accent)
            case .pro: return (Color.purple.opacity(0.15), Color.purple.opacity(0.9))
            }
        }()
        return Text(text)
            .font(.app(size: 11, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(Capsule())
    }

    /// Visible le dimanche, aujourd'hui ou passé (pour rattraper un bilan oublié), même vide car
    /// c'est un rappel.
    @ViewBuilder
    private var weeklyCheckInSection: some View {
        if weekday == 1 && !isFuture {
            SectionGroup { weeklyCheckInContent }
        }
    }

    @ViewBuilder
    private var weeklyCheckInContent: some View {
            if let existing = existingWeeklyCheckIn {
                SectionLabel(text: "Bilan hebdomadaire")
                NavigationLink {
                    WeeklyCheckInDetailView(checkIn: existing)
                } label: {
                    AppCard {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.app(size: 19))
                                .foregroundStyle(AppTheme.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bilan de la semaine fait")
                                    .font(.app(size: 14, weight: .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                Text("Semaine du \(formatted(existing.weekDate))")
                                    .font(.app(size: 12))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.app(size: 13, weight: .semibold))
                                .foregroundStyle(AppTheme.placeholder)
                        }
                    }
                }
                .buttonStyle(.plain)
            } else {
                SectionLabel(text: "Bilan hebdomadaire")
                AppCard {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.app(size: 16, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                        Text("Bilan hebdomadaire")
                            .font(AppTheme.Font.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    Text("C'est dimanche — prends deux minutes pour faire le point sur ta semaine.")
                        .font(.app(size: 13))
                        .foregroundStyle(AppTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        showingWeeklyCheckInEntry = true
                    } label: {
                        Text("Commencer le bilan")
                            .primaryButtonStyle()
                    }
                    .buttonStyle(.plain)
                }
            }
    }

    private var measurementCard: some View {
        AppCard {
            VStack(spacing: 0) {
                ForEach(Array(dayMeasurements.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { Divider().overlay(AppTheme.border) }
                    NavigationLink {
                        MeasurementDetailView(type: entry.type)
                    } label: {
                        HStack(spacing: 10) {
                            Text(measurementBadge(entry.type))
                                .font(.app(size: 9, weight: .bold))
                                .frame(width: 26, height: 26)
                                .foregroundStyle(AppTheme.coralText)
                                .background(AppTheme.accent.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.type.rawValue)
                                    .font(.app(size: 13, weight: .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                let previous = previousMeasurement(before: entry)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text("\(entry.value.formatted())\(entry.type.unit)")
                                        .font(.app(size: 13, weight: .semibold))
                                        .foregroundStyle(AppTheme.textSecondary)
                                    if let previous {
                                        let delta = entry.value - previous.value
                                        MeasurementDeltaPill(
                                            delta: delta,
                                            unit: entry.type.unit,
                                            colors: MeasurementProgressionStyle.colors(delta: delta, objective: matchingObjective(for: entry.type))
                                        )
                                    }
                                }
                                if let previous {
                                    Text("depuis le \(AppDateFormat.dayFullMonth.string(from: previous.date))")
                                        .font(.app(size: 10))
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.app(size: 12))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sleepCard: some View {
        AppCard(verticalPadding: 0) {
            if let log = daySleepLog {
                VStack(spacing: 0) {
                    if let wakeTime = log.wakeTime {
                        sleepRow(log: log, moment: .reveil, icon: "sun.max.fill", time: wakeTime, energy: log.wakeEnergy, stomach: log.wakeStomach, durationLabel: sleepDurationLabel)
                    }
                    if log.wakeTime != nil && log.bedTime != nil {
                        Divider().overlay(AppTheme.border)
                    }
                    if let bedTime = log.bedTime {
                        sleepRow(log: log, moment: .coucher, icon: "moon.stars.fill", time: bedTime, energy: log.bedEnergy, stomach: log.bedStomach, durationLabel: nil)
                    }
                }
            }
        }
    }

    private func sleepRow(log: SleepLog, moment: SleepMoment, icon: String, time: Date, energy: EnergyLevel?, stomach: StomachState?, durationLabel: String?) -> some View {
        NavigationLink {
            SleepDetailView(log: log, moment: moment)
        } label: {
            HStack(spacing: 10) {
                let isReveil = moment == .reveil
                Image(systemName: icon)
                    .font(.app(size: 16))
                    .foregroundStyle(isReveil ? AppTheme.wakeIcon : AppTheme.bedIcon)
                    .frame(width: 34, height: 34)
                    .background(isReveil ? AppTheme.wakeTint : AppTheme.bedTint)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(moment.title) · \(time.formatted(date: .omitted, time: .shortened))")
                        .font(.app(size: 14, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("\(energy?.label ?? "") · \(stomach?.label ?? "")")
                        .font(.app(size: 12))
                        .foregroundStyle(AppTheme.textSecondary)
                    if let durationLabel {
                        HStack(spacing: 4) {
                            Image(systemName: "bed.double.fill")
                                .font(.app(size: 10))
                            Text(durationLabel)
                                .font(.app(size: 11, weight: .medium))
                        }
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.background)
                        .clipShape(Capsule())
                        .padding(.top, 2)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.app(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var mealCard: some View {
        AppCard {
            VStack(spacing: 0) {
                ForEach(dayMeals) { meal in
                    if meal.id != dayMeals.first?.id {
                        Divider().overlay(AppTheme.border)
                    }
                    NavigationLink {
                        MealDetailView(meal: meal)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: meal.sensation.icon)
                                .font(.app(size: 12, weight: .bold))
                                .frame(width: 26, height: 26)
                                .foregroundStyle(meal.sensation.categoryColor.text)
                                .background(meal.sensation.categoryColor.background)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(meal.title)
                                    .font(.app(size: 13, weight: .medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Text(meal.sensation.rawValue)
                                    .font(.app(size: 11))
                                    .foregroundStyle(meal.sensation.categoryColor.text)
                            }
                            Spacer()
                            Text(meal.dateTime.formatted(date: .omitted, time: .shortened))
                                .font(.app(size: 12))
                                .foregroundStyle(AppTheme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.app(size: 12))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var transitSectionHeader: some View {
        HStack {
            SectionLabel(text: "Transit")
            Spacer()
            if transitRevealed {
                Button {
                    transitRevealed = false
                } label: {
                    Image(systemName: "eye.slash")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.trailing, 4)
            }
        }
    }

    private var transitCard: some View {
        ZStack {
            AppCard {
                transitLogsList
            }
            .blur(radius: transitRevealed ? 0 : 8)
            .allowsHitTesting(transitRevealed)

            if !transitRevealed {
                Button {
                    transitRevealed = true
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "eye")
                            .font(.app(size: 17, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                            .frame(width: 40, height: 40)
                            .background(AppTheme.surface)
                            .overlay(Circle().stroke(AppTheme.border, lineWidth: 0.5))
                            .clipShape(Circle())
                        Text("Afficher")
                            .font(.app(size: 13, weight: .medium))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var transitLogsList: some View {
        VStack(spacing: 0) {
            ForEach(dayTransitLogs) { log in
                        if log.id != dayTransitLogs.first?.id {
                            Divider().overlay(AppTheme.border)
                        }
                        NavigationLink {
                            TransitDetailView(log: log)
                        } label: {
                            HStack(spacing: 10) {
                                Text("\(log.bristolType.rawValue)")
                                    .font(.app(size: 12, weight: .bold))
                                    .frame(width: 26, height: 26)
                                    .foregroundStyle(log.bristolType.categoryColor.text)
                                    .background(log.bristolType.categoryColor.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(log.bristolType.shortDescription)
                                        .font(.app(size: 13, weight: .medium))
                                        .foregroundStyle(AppTheme.textPrimary)
                                    Text(log.bristolType.category)
                                        .font(.app(size: 11))
                                        .foregroundStyle(log.bristolType.categoryColor.text)
                                }
                                Spacer()
                                Text(log.dateTime.formatted(date: .omitted, time: .shortened))
                                    .font(.app(size: 12))
                                    .foregroundStyle(AppTheme.textSecondary)
                                Image(systemName: "chevron.right")
                                    .font(.app(size: 12))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Bouton « + »

    private var addMenuOverlay: some View {
        ZStack(alignment: .bottomTrailing) {
            if showingAddMenu {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture { showingAddMenu = false }
                    .transition(.opacity)
            }
            VStack(alignment: .trailing, spacing: 12) {
                if showingAddMenu {
                    addMenu
                        .transition(.scale(scale: 0.8, anchor: .bottomTrailing).combined(with: .opacity))
                }
                Button {
                    showingAddMenu.toggle()
                } label: {
                    Image(systemName: "plus")
                        .font(.app(size: 21, weight: .semibold))
                        .rotationEffect(.degrees(showingAddMenu ? 45 : 0))
                        .foregroundStyle(.white)
                        .frame(width: 58, height: 58)
                        .background(AppTheme.accent)
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showingAddMenu ? "Fermer le menu d'ajout" : "Ajouter")
            }
            .padding(.trailing, 18)
            // Remonte le temps d'un message de confirmation, pour ne pas masquer son « Annuler ».
            .padding(.bottom, toast.current == nil ? 16 : 78)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .animation(.snappy(duration: 0.22), value: showingAddMenu)
        .animation(.snappy, value: toast.current?.id)
    }

    /// Sommeil, repas, transit et mesures ne se saisissent que pour aujourd'hui ; une séance peut
    /// être ajoutée n'importe quel jour.
    private var addMenu: some View {
        VStack(spacing: 0) {
            addMenuRow("Séance", icon: "dumbbell.fill", color: AppTheme.accent) { showingAddAdHocSession = true }
            if isToday {
                if daySleepLog?.wakeTime == nil {
                    addMenuDivider
                    addMenuRow("Réveil", icon: "sun.max.fill", color: AppTheme.wakeIcon) { showingSleepSheet = .reveil }
                }
                if daySleepLog?.bedTime == nil {
                    addMenuDivider
                    addMenuRow("Coucher", icon: "moon.stars.fill", color: AppTheme.bedIcon) { showingSleepSheet = .coucher }
                }
                addMenuDivider
                addMenuRow("Repas", icon: "fork.knife", color: AppTheme.secondary) { showingMealSheet = true }
                addMenuDivider
                addMenuRow("Transit", icon: "circle.circle", color: AppTheme.textSecondary) { showingTransitSheet = true }
                addMenuDivider
                addMenuRow("Mesure", icon: "ruler", color: AppTheme.coralText) { showingAddMeasurement = true }
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 220)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }

    private var addMenuDivider: some View {
        Divider().overlay(AppTheme.border)
    }

    private func addMenuRow(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            showingAddMenu = false
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.app(size: 14))
                    .foregroundStyle(color)
                    .frame(width: 24)
                Text(title)
                    .font(.app(size: 15, weight: .medium))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
