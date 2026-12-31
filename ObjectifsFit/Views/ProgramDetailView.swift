import SwiftUI
import SwiftData

struct ProgramDetailView: View {
    @Bindable var program: TrainingProgram
    @Environment(\.dismiss) private var dismiss
    @Query private var allCycles: [Cycle]

    @State private var showingCreateCycle = false
    @State private var showingEdit = false
    @State private var principalExpanded = false
    @State private var indicatorsExpanded = false

    /// Au-delà de ce nombre, la liste se replie derrière "Voir plus" — les objectifs principaux
    /// n'ont pas de limite stricte (juste une recommandation de 2), donc rien n'empêche d'en créer
    /// beaucoup, pareil pour les indicateurs qui peuvent facilement s'accumuler.
    private let collapsedObjectiveCount = 2

    private var sortedCycles: [Cycle] {
        let programID = program.id
        return allCycles
            .filter { $0.program?.id == programID }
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

                SectionGroup {
                    HStack {
                        SectionLabel(text: "Cycles")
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
        let visible = principalExpanded ? objectives : Array(objectives.prefix(collapsedObjectiveCount))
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
                    ForEach(visible) { objective in
                        ObjectiveCardView(objective: objective)
                    }
                }
                showMoreButton(count: objectives.count, expanded: $principalExpanded)
            }
        }
    }

    private var indicatorsSection: some View {
        let objectives = program.secondaryObjectives
        let visible = indicatorsExpanded ? objectives : Array(objectives.prefix(collapsedObjectiveCount * 2))
        return SectionGroup {
            sectionTitle("Indicateurs", icon: "chart.line.uptrend.xyaxis")
            if objectives.isEmpty {
                AppCard {
                    Text("Aucun indicateur défini.")
                        .font(.app(size: 14))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(visible) { objective in
                        IndicatorTileView(objective: objective)
                    }
                }
                showMoreButton(count: objectives.count, limit: collapsedObjectiveCount * 2, expanded: $indicatorsExpanded)
            }
        }
    }

    @ViewBuilder
    private func showMoreButton(count: Int, limit: Int? = nil, expanded: Binding<Bool>) -> some View {
        if count > (limit ?? collapsedObjectiveCount) {
            Button {
                expanded.wrappedValue.toggle()
            } label: {
                CollapsibleHeaderLabel(isExpanded: expanded.wrappedValue) {
                    Text(expanded.wrappedValue ? "Voir moins" : "Voir plus")
                        .font(.app(size: 13, weight: .medium))
                        .foregroundStyle(AppTheme.accent)
                }
            }
            .padding(.top, 2)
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
                            HStack(spacing: 6) {
                                ForEach(cycle.objectifsPrincipaux) { quality in
                                    Text(quality.rawValue)
                                        .font(.app(size: 11, weight: .medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(AppTheme.accent.opacity(0.12))
                                        .foregroundStyle(AppTheme.accent)
                                        .clipShape(Capsule())
                                }
                            }
                        }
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

    private func formatted(_ date: Date) -> String {
        AppDateFormat.dayMonthYear.string(from: date)
    }
}
