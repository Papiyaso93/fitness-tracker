import SwiftUI
import SwiftData

/// Page de détail d'un cycle — infos, qualités, objectifs du cycle, et (à venir) la configuration
/// des semaines d'entraînement.
struct CycleDetailView: View {
    @Bindable var cycle: Cycle
    @Environment(\.dismiss) private var dismiss
    @Query private var allSessions: [CycleSession]

    @State private var showingEdit = false

    private func sessionsForWeek(_ week: Int) -> [CycleSession] {
        allSessions.filter { $0.cycle?.id == cycle.id && $0.weekNumber == week }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                AppCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .font(.app(size: 12))
                            Text("Du \(formatted(cycle.startDate)) au \(formatted(cycle.endDate))")
                                .font(.app(size: 12))
                        }
                        .foregroundStyle(AppTheme.textSecondary)
                        HStack {
                            Text(cycle.name)
                                .font(AppTheme.Font.cardTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Spacer()
                            statusTag
                        }

                        if !cycle.objectifsPrincipaux.isEmpty {
                            axisTags
                        }
                    }
                }

                CycleBilanCardView(cycle: cycle)

                SectionGroup {
                    SectionLabel(text: "Objectifs du cycle")
                    if cycle.sortedObjectives.isEmpty {
                        AppCard {
                            Text("Aucun objectif défini pour ce cycle.")
                                .font(.app(size: 14))
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                    } else {
                        VStack(spacing: 10) {
                            ForEach(cycle.sortedObjectives) { objective in
                                ObjectiveCardView(objective: objective)
                            }
                        }
                    }
                }
                SectionGroup {
                    SectionLabel(text: "Semaines")
                    VStack(spacing: 10) {
                        ForEach(1...cycle.weekCount, id: \.self) { week in
                            NavigationLink {
                                WeekDetailView(cycle: cycle, weekNumber: week)
                            } label: {
                                weekRow(week)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AppTheme.background)
        .navigationTitle("Cycle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Modifier") {
                    showingEdit = true
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            EditCycleView(cycle: cycle) {
                showingEdit = false
                dismiss()
            }
        }
    }

    private var statusTag: some View {
        ProgramStatusTag(status: cycle.status)
    }

    private func weekRow(_ week: Int) -> some View {
        let sessions = sessionsForWeek(week)
        return AppCard {
            HStack {
                Text("Semaine \(week)")
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                Text(sessions.isEmpty ? "Vide" : "\(sessions.count) séance\(sessions.count > 1 ? "s" : "")")
                    .font(.app(size: 13))
                    .foregroundStyle(AppTheme.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.app(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private var cycleSessions: [CycleSession] {
        allSessions.filter { $0.cycle?.id == cycle.id }
    }

    /// Un tag par axe avec le nombre de séances du cycle qui le travaillent, pour vérifier que le
    /// plan colle au focus du cycle.
    private var axisTags: some View {
        FlowLayout(spacing: 6) {
            ForEach(cycle.objectifsPrincipaux) { quality in
                let count = cycleSessions.filter { $0.objective == quality }.count
                Text("\(quality.rawValue) · \(count) séance\(count > 1 ? "s" : "")")
                    .font(.app(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppTheme.textPrimary.opacity(0.07))
                    .foregroundStyle(AppTheme.textPrimary)
                    .clipShape(Capsule())
            }
        }
    }

    private func formatted(_ date: Date) -> String {
        AppDateFormat.dayMonthYear.string(from: date)
    }
}
