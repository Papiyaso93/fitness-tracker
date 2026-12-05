import SwiftUI

/// « Modifier » / « OK » dans un titre de section : active la suppression de lignes native.
struct EditListButton: View {
    @Binding var isEditing: Bool

    var body: some View {
        Button(isEditing ? "OK" : "Modifier") {
            withAnimation { isEditing.toggle() }
        }
        .font(.app(size: 13, weight: .medium))
        .foregroundStyle(AppTheme.accent)
        .textCase(nil)
    }
}

struct AddRowButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .fontWeight(.medium)
                .foregroundStyle(AppTheme.accent)
        }
    }
}

/// Un palier de dropset en cours de saisie.
struct DropStep: Identifiable {
    let id = UUID()
    var weight = ""
    var reps = ""

    var isComplete: Bool { parseDecimal(weight) != nil && Int(reps) != nil }

    static var initial: [DropStep] { [DropStep(), DropStep()] }
}

/// Les paliers d'un dropset, à la saisie comme à la planification. Un dropset en garde au moins
/// deux : « Modifier » n'apparaît qu'à partir du troisième. Le formulaire parent applique le
/// mode édition (`editMode`) à partir de `isEditing`.
struct DropStepsSection: View {
    @Binding var steps: [DropStep]
    @Binding var isEditing: Bool
    /// Libellé du champ de charge, lu par VoiceOver.
    let weightLabel: String

    private enum Field: Hashable {
        case weight(UUID)
        case reps(UUID)
    }

    @FocusState private var focused: Field?

    private var canRemove: Bool { steps.count > 2 }

    var body: some View {
        Section {
            ForEach($steps) { $step in
                let index = steps.firstIndex { $0.id == step.id } ?? 0
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .foregroundStyle(AppTheme.textSecondary)
                        .frame(width: 18, alignment: .leading)
                    textField($step.weight, unit: "kg", label: weightLabel, field: .weight(step.id), keyboard: .decimalPad)
                    textField($step.reps, unit: "reps", label: "Répétitions", field: .reps(step.id), keyboard: .numberPad)
                }
            }
            .onDelete(perform: canRemove ? remove : nil)

            AddRowButton(title: "Ajouter un palier") { add() }
        } header: {
            HStack {
                formSectionHeader("Paliers", required: true)
                Spacer()
                if canRemove { EditListButton(isEditing: $isEditing) }
            }
        }
        .onChange(of: isEditing) { _, editing in
            if editing { focused = nil }
        }
    }

    private func textField(_ text: Binding<String>, unit: String, label: String, field: Field, keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.center)
                .focused($focused, equals: field)
                .fixedSize()
                .accessibilityLabel(label)
            Text(unit)
                .font(.app(size: 13))
                .foregroundStyle(AppTheme.textSecondary)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(AppTheme.neutralFill, in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(focused == field ? AppTheme.accent : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
        .onTapGesture { focused = field }
    }

    private func remove(at offsets: IndexSet) {
        focused = nil
        steps.remove(atOffsets: offsets)
        // Sinon un troisième palier ajouté ensuite rouvrirait le mode édition tout seul.
        if steps.count <= 2 { isEditing = false }
    }

    private func add() {
        let step = DropStep()
        steps.append(step)
        // Le champ n'existe qu'après le rendu de la nouvelle ligne.
        Task { @MainActor in focused = .weight(step.id) }
    }
}
