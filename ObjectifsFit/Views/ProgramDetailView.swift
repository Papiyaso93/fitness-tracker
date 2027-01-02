import SwiftUI
import SwiftData

struct ProgramDetailView: View {
    @Bindable var program: TrainingProgram
    @Environment(\.dismiss) private var dismiss
    @Query private var allCycles: [Cycle]
    @Query private var allSessions: [CycleSession]

    @State private var showingCreateCycle = false
    @State private var showingEdit = false

    private var sortedCycles: [Cycle] {
        let programID = program.id
        return allCycles
            .filter { $0.program?.id == programID && !$0.isProgramPlan }
            .sorted { $0.startDate < $1.startDate }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        Text(program.title)
                            .font(.app(size: 28, weight: .bold))
                            .foregroundStyle(AppTheme.textPrimary)
                        Spacer(minLength: 8)
                        statusTag
                            .padding(.top, 8)
                    }
                    if program.startDate != nil || program.endDate != nil {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .font(.app(size: 12))
                            Text(dateRangeLabel)
                                .font(.app(size: 13))
                        }
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.textPrimary.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if let description = program.programDescription, !description.isEmpty {
                        Text(description)
                            .font(.app(size: 14))
                            .foregroundStyle(AppTheme.textSecondary)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 2)

                ProgramBilanCardView(program: program)

                principalSection

                indicatorsSection

                planSection

                SectionGroup {
                    HStack {
                        sectionTitle("Cycles", icon: "arrow.triangle.2.circlepath")
                        Spacer()
                        Button {
                            showingCreateCycle = true
                        } label: {
                            AddPill(filled: false)
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 4)
                    }
                    if sortedCycles.isEmpty {
                        AppCard {
                            Text("Aucun cycle")
                                .font(.app(size: 14))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                    } else {
                        VStack(spacing: 10) {
                            ForEach(sortedCycles) { cycle in
                                cycleRow(cycle)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AppTheme.background)
        .navigationTitle("Programme")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Modifier") {
                    showingEdit = true
                }
            }
        }
        .sheet(isPresented: $showingCreateCycle) {
            CreateCycleView(program: program)
        }
        .sheet(isPresented: $showingEdit) {
            EditProgramView(program: program) {
                showingEdit = false
                dismiss()
            }
        }
    }

    private var statusTag: some View {
        statusTag(program.status)
    }

    private func statusTag(_ status: ProgramStatus) -> some View {
        ProgramStatusTag(status: status)
    }

    private var dateRangeLabel: String {
        switch (program.startDate, program.endDate) {
        case let (start?, end?): return "Du \(formatted(start)) au \(formatted(end))"
        case let (start?, nil): return "Depuis le \(formatted(start))"
        case let (nil, end?): return "Jusqu'au \(formatted(end))"
        default: return ""
        }
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.app(size: 15, weight: .semibold))
            Text(title)
                .font(.app(size: 18, weight: .bold))
        }
        .foregroundStyle(AppTheme.textPrimary)
        .padding(.horizontal, 4)
    }

    private var principalSection: some View {
        let objectives = program.principalObjectives
        return SectionGroup {
            sectionTitle("Objectifs", icon: "target")
            if objectives.isEmpty {
                AppCard {
                    Text("Aucun objectif principal défini.")
                        .font(.app(size: 14))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(objectives) { objective in
                        ObjectiveCardView(objective: objective)
                    }
                }
            }
        }
    }

    private var indicatorsSection: some View {
        let objectives = program.secondaryObjectives
        return SectionGroup {
            sectionTitle("Indicateurs", icon: "chart.line.uptrend.xyaxis")
            if objectives.isEmpty {
                AppCard {
                    Text("Aucun indicateur défini.")
                        .font(.app(size: 14))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(objectives) { objective in
                        IndicatorTagView(objective: objective)
                    }
                }
            }
        }
    }

    /// Semaines du plan non reprises par un cycle, avec leurs séances.
    private var planWeeks: [Int] {
        guard let plan = program.planCycle else { return [] }
        return ProgramPlan.visibleWeeks(of: plan, cycles: sortedCycles, sessions: allSessions)
    }

    /// Montré tant que le plan a des semaines hors cycles, ou quand le programme n'a aucun cycle
    /// (c'est alors là qu'on planifie).
    @ViewBuilder
    private var planSection: some View {
        let plan = program.planCycle
        let sessionsInPlan = plan.map { plan in
            allSessions.filter { $0.cycle?.id == plan.id && planWeeks.contains($0.weekNumber) }
        } ?? []
        let plannedWeeks = Set(sessionsInPlan.map(\.weekNumber)).count
        if sortedCycles.isEmpty || plannedWeeks > 0 {
            SectionGroup {
                sectionTitle("Plan", icon: "calendar")
                NavigationLink {
                    ProgramPlanView(program: program)
                } label: {
                    AppCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Semaines du programme")
                                    .font(.app(size: 15, weight: .semibold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                Text(plannedWeeks == 0
                                     ? "Aucune semaine planifiée"
                                     : "\(plannedWeeks) semaine\(plannedWeeks > 1 ? "s" : "") planifiée\(plannedWeeks > 1 ? "s" : "") · \(sessionsInPlan.count) séance\(sessionsInPlan.count > 1 ? "s" : "")")
                                    .font(.app(size: 13))
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.app(size: 12))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func cycleRow(_ cycle: Cycle) -> some View {
        NavigationLink {
            CycleDetailView(cycle: cycle)
        } label: {
            AppCard {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar")
                                .font(.app(size: 11))
                            Text("Du \(formatted(cycle.startDate)) au \(formatted(cycle.endDate))")
                                .font(.app(size: 12))
                        }
                        .foregroundStyle(AppTheme.textSecondary)
                        Text(cycle.name)
                            .font(.app(size: 15, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                        if !cycle.objectifsPrincipaux.isEmpty {
                            FlowLayout(spacing: 6) {
                                ForEach(cycle.objectifsPrincipaux) { quality in
                                    Text(quality.rawValue)
                                        .font(.app(size: 11, weight: .medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(AppTheme.textPrimary.opacity(0.07))
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        Text(cycleSummary(cycle))
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 8) {
                        statusTag(cycle.status)
                        Image(systemName: "chevron.right")
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func cycleSummary(_ cycle: Cycle) -> String {
        let objectives = cycle.objectives.count
        let sessions = allSessions.filter { $0.cycle?.id == cycle.id }.count
        let weeks = cycle.weekCount
        return "\(objectives) objectif\(objectives > 1 ? "s" : "") · \(weeks) semaine\(weeks > 1 ? "s" : "") · \(sessions) séance\(sessions > 1 ? "s" : "")"
    }

    private func formatted(_ date: Date) -> String {
        AppDateFormat.dayMonthYear.string(from: date)
    }
}
