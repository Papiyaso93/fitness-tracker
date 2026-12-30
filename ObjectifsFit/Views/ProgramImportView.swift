import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Import d'un programme préparé avec Claude (même format JSON que l'export) : ajoute ce qui est
/// nouveau et met à jour le plan existant, après un aperçu des changements.
struct ProgramImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss

    @State private var isShowingPicker = false
    @State private var payload: BilanExportPayload?
    @State private var preview: ProgramUpdater.Preview?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Importe un fichier préparé avec Claude : un nouveau programme, ou la mise à jour d'un programme existant.")
                        .font(.app(size: 13))
                        .foregroundStyle(AppTheme.textSecondary)

                    Button {
                        isShowingPicker = true
                    } label: {
                        AppCard {
                            HStack {
                                Text("Choisir un fichier de programme")
                                    .font(.app(size: 15, weight: .medium))
                                    .foregroundStyle(AppTheme.accent)
                                Spacer()
                                Image(systemName: "arrow.down.doc")
                                    .foregroundStyle(AppTheme.accent)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    if let errorMessage {
                        Text(errorMessage).font(.app(size: 13)).foregroundStyle(.red)
                    }

                    if let preview {
                        previewContent(preview)
                    }
                }
                .padding(16)
            }
            .background(AppTheme.background)
            .navigationTitle("Importer un programme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .fileImporter(isPresented: $isShowingPicker, allowedContentTypes: [.json]) { pickerResult in
                switch pickerResult {
                case .success(let url):
                    load(url)
                case .failure:
                    errorMessage = "Sélection du fichier annulée ou impossible."
                }
            }
        }
    }

    @ViewBuilder
    private func previewContent(_ preview: ProgramUpdater.Preview) -> some View {
        if preview.hasChanges {
            SectionLabel(text: "Ce qui va changer")
            AppCard {
                VStack(alignment: .leading, spacing: 12) {
                    changeGroup("Nouveaux programmes", preview.newPrograms)
                    changeGroup("Programmes mis à jour", preview.updatedPrograms)
                    changeGroup("Nouveaux cycles", preview.newCycles)
                    changeGroup("Cycles mis à jour", preview.updatedCycles)
                    changeGroup("Séances modifiées", preview.modifiedSessions)
                    changeGroup("Séances ajoutées", preview.addedSessions)
                    changeGroup("Séances supprimées", preview.removedSessions, color: .red)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            AppCard {
                Text("Aucun changement dans le programme.")
                    .font(.app(size: 13))
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        ForEach(preview.warnings, id: \.self) { warning in
            Text(warning).font(.app(size: 12)).foregroundStyle(AppTheme.yellowText)
        }

        AppCard {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.fill").foregroundStyle(AppTheme.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ton historique ne change pas")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    if let detail = protectedDetail(preview) {
                        Text(detail).font(.app(size: 12)).foregroundStyle(AppTheme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }

        Button {
            apply()
        } label: {
            Text("Appliquer").primaryButtonStyle()
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func changeGroup(_ title: String, _ items: [String], color: Color = AppTheme.textPrimary) -> some View {
        if !items.isEmpty {
            ChangeGroupView(title: title, items: items, color: color)
        }
    }

    private func protectedDetail(_ preview: ProgramUpdater.Preview) -> String? {
        guard preview.protectedCount > 0 else { return nil }
        let plural = preview.protectedCount > 1 ? "s" : ""
        var text = "\(preview.protectedCount) séance\(plural) saisie\(plural) protégée\(plural)"
        if preview.protectedChangesIgnored > 0 {
            text += ", dont \(preview.protectedChangesIgnored) que le fichier voulait modifier"
        }
        return text + "."
    }

    private func load(_ url: URL) {
        do {
            let loaded = try ProgramUpdater.read(url: url)
            preview = try ProgramUpdater.preview(loaded, context: context)
            payload = loaded
            errorMessage = nil
        } catch {
            payload = nil
            preview = nil
            errorMessage = "Impossible de lire ce fichier de programme."
        }
    }

    private func apply() {
        guard let payload else { return }
        do {
            try PreUpdateBackup.write(context: context)
        } catch {
            errorMessage = "La sauvegarde a échoué, rien n'a été modifié."
            return
        }
        do {
            try ProgramUpdater.apply(payload, context: context)
            toast.show("Programme mis à jour")
            dismiss()
        } catch {
            context.rollback()
            errorMessage = "La mise à jour a échoué."
        }
    }
}

/// Groupe repliable de l'aperçu d'import — même en-tête que les autres listes dépliables de l'app.
private struct ChangeGroupView: View {
    let title: String
    let items: [String]
    let color: Color
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation { isExpanded.toggle() }
            } label: {
                CollapsibleHeaderLabel(isExpanded: isExpanded) {
                    Text(title).font(.app(size: 14)).foregroundStyle(color)
                    Spacer()
                    Text("\(items.count)").font(.app(size: 14, weight: .semibold)).foregroundStyle(color)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            if isExpanded {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Text(item).font(.app(size: 12)).foregroundStyle(AppTheme.textSecondary)
                }
            }
        }
    }
}
