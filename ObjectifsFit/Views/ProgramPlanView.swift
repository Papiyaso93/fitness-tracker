import SwiftUI
import SwiftData

/// Semaines du plan d'un programme : celles qui ne sont dans aucun cycle. Chaque semaine s'ouvre
/// sur le même écran que pour un cycle.
struct ProgramPlanView: View {
    let program: TrainingProgram

    @Environment(\.modelContext) private var context
    @Query private var allSessions: [CycleSession]

    private var plan: Cycle? { program.planCycle }

    private func weekLabel(_ week: Int, in plan: Cycle) -> String? {
        guard let monday = plan.date(forWeek: week, weekday: 2),
              let sunday = Calendar.current.date(byAdding: .day, value: 6, to: monday) else { return nil }
        return "\(AppDateFormat.dayMonth.string(from: monday)) – \(AppDateFormat.dayMonth.string(from: sunday))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                SectionGroup {
                    SectionLabel(text: "Semaines")
                    if let plan {
                        VStack(spacing: 10) {
                            ForEach(ProgramPlan.visibleWeeks(of: plan, cycles: program.regularCycles, sessions: allSessions), id: \.self) { week in
                                NavigationLink {
                                    WeekDetailView(cycle: plan, weekNumber: week)
                                } label: {
                                    weekRow(week, plan: plan)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Button {
                            ProgramPlan.addWeek(to: plan)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("Ajouter une semaine")
                            }
                            .font(.app(size: 14, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                            .padding(.top, 4)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AppTheme.background)
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            ProgramPlan.ensurePlan(for: program, context: context)
        }
    }

    private func weekRow(_ week: Int, plan: Cycle) -> some View {
        let count = allSessions.filter { $0.cycle?.id == plan.id && $0.weekNumber == week }.count
        return AppCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Semaine \(week)")
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    if let label = weekLabel(week, in: plan) {
                        Text(label)
                            .font(.app(size: 12))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }
                Spacer()
                Text(count == 0 ? "Vide" : "\(count) séance\(count > 1 ? "s" : "")")
                    .font(.app(size: 13))
                    .foregroundStyle(AppTheme.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.app(size: 12))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }
}
