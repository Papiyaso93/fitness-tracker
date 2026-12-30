import SwiftUI
import SwiftData

/// Constructeur de programme générique (Programme/Cycle/CycleSession).
struct ProgramBuilderView: View {
    @Query private var programs: [TrainingProgram]

    @State private var showingCreateSheet = false
    @State private var showingImportSheet = false

    private var sortedPrograms: [TrainingProgram] {
        func statusRank(_ status: ProgramStatus) -> Int {
            switch status {
            case .enCours: return 0
            case .aVenir: return 1
            case .termine: return 2
            }
        }
        return programs.sorted { lhs, rhs in
            let lhsRank = statusRank(lhs.status)
            let rhsRank = statusRank(rhs.status)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return (lhs.startDate ?? .distantFuture) < (rhs.startDate ?? .distantFuture)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    if sortedPrograms.isEmpty {
                        emptyState
                    } else {
                        SectionGroup {
                            HStack {
                                SectionLabel(text: "Programmes")
                                Spacer()
                                Button {
                                    showingCreateSheet = true
                                } label: {
                                    AddPill(filled: false)
                                }
                                .buttonStyle(.plain)
                                .padding(.trailing, 4)
                            }
                            VStack(spacing: 10) {
                                ForEach(sortedPrograms) { program in
                                    NavigationLink {
                                        ProgramDetailView(program: program)
                                    } label: {
                                        programRow(program)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Button {
                            showingImportSheet = true
                        } label: {
                            Label("Importer un programme", systemImage: "square.and.arrow.down")
                                .font(.app(size: 15, weight: .medium))
                        }
                        .padding(.top, 16)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(AppTheme.background)
            .navigationTitle("Programme")
            .sheet(isPresented: $showingCreateSheet) {
                CreateProgramView()
            }
            .sheet(isPresented: $showingImportSheet) {
                ProgramImportView()
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Text("📋")
                .font(.app(size: 36))
            Text("Aucun programme")
                .font(AppTheme.Font.cardTitle)
                .foregroundStyle(AppTheme.textPrimary)
            Text("Organise tes séances et suis tes objectifs sur la durée.")
                .font(.app(size: 14))
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                showingCreateSheet = true
            } label: {
                Text("Créer mon programme")
                    .primaryButtonStyle()
            }
            .buttonStyle(.plain)
            .padding(.top, 6)

            Button {
                showingImportSheet = true
            } label: {
                Label("Importer un programme", systemImage: "square.and.arrow.down")
                    .font(.app(size: 14, weight: .medium))
                    .foregroundStyle(AppTheme.accent)
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private func programRow(_ program: TrainingProgram) -> some View {
        AppCard {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if let dateRangeLabel = dateRangeLabel(program) {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar")
                                .font(.app(size: 11))
                            Text(dateRangeLabel)
                                .font(.app(size: 12))
                        }
                        .foregroundStyle(AppTheme.textSecondary)
                    }
                    Text(program.title)
                        .font(.app(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    objectiveLines(for: program)
                }
                Spacer(minLength: 0)
                VStack(spacing: 8) {
                    statusTag(program.status)
                        .padding(.top, -2)
                    Image(systemName: "chevron.right")
                        .font(.app(size: 12))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
        }
    }

    /// Objectifs principaux en lignes (nom à gauche, valeur chiffrée à droite). Les indicateurs ne
    /// sont pas listés ici (ce ne sont pas des objectifs). Un nom trop long se coupe avec « … »
    /// au lieu de déformer la carte.
    @ViewBuilder
    private func objectiveLines(for program: TrainingProgram) -> some View {
        let objectives = program.principalObjectives
        if !objectives.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(objectives.enumerated()), id: \.element.id) { index, objective in
                    if index > 0 { Divider().overlay(AppTheme.border) }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(objective.name)
                            .font(.app(size: 13))
                            .foregroundStyle(AppTheme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if let value = objective.compactValue {
                            Text(value)
                                .font(.app(size: 13, weight: .semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.vertical, 5)
                }
            }
        }
    }

    private func dateRangeLabel(_ program: TrainingProgram) -> String? {
        switch (program.startDate, program.endDate) {
        case let (start?, end?): return "Du \(formatted(start)) au \(formatted(end))"
        case let (start?, nil): return "Depuis le \(formatted(start))"
        case let (nil, end?): return "Jusqu'au \(formatted(end))"
        default: return nil
        }
    }

    private func formatted(_ date: Date) -> String {
        AppDateFormat.dayMonthYear.string(from: date)
    }

    private func statusTag(_ status: ProgramStatus) -> some View {
        // À venir bleu, En cours vert, Terminé gris : plus d'orange, réservé aux actions.
        let (text, fill): (Color, Color) = {
            switch status {
            case .aVenir: return (Color(light: "3A5F95", dark: "9DBBE8"), Color(light: "E3ECF8", dark: "22314A"))
            case .enCours: return (Color(light: "2F6B3B", dark: "9BD3A6"), Color(light: "E3F1E4", dark: "223A27"))
            case .termine: return (Color(light: "6B6259", dark: "B5ADA3"), Color(light: "EDEAE5", dark: "33302C"))
            }
        }()
        return Text(status.rawValue)
            .font(.app(size: 11, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(fill)
            .foregroundStyle(text)
            .clipShape(Capsule())
    }
}
