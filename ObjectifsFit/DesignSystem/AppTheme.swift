import SwiftUI

extension UIColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = CGFloat((value & 0xFF0000) >> 16) / 255
        let g = CGFloat((value & 0x00FF00) >> 8) / 255
        let b = CGFloat(value & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// Couleur qui bascule entre une variante claire et une variante sombre selon l'apparence
    /// de l'iPhone — contrairement à `Color(hex:)` qui reste fixe dans les deux modes.
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// Champ de sélection en menu natif, réutilisable — remplace le style natif orange (chevron
/// haut/bas) par un texte neutre + chevron bas, comme "Objectif de la séance". Deux inits :
/// sélection facultative (placeholder gris tant que rien n'est choisi) ou obligatoire (toujours
/// une valeur affichée, ex: Sensation, Mode de résistance).
struct AppMenuField<Value: Hashable>: View {
    let label: String
    let placeholder: String
    let options: [(value: Value, label: String)]
    @Binding var selection: Value?
    var disabled: Bool = false
    var required: Bool = false
    /// À false, n'affiche que la valeur/placeholder + chevron, sans répéter le nom du champ — pour
    /// les champs seuls dans leur Section (le header de Section fait déjà office de label), comme
    /// "Objectif de la séance". Garder à true quand plusieurs champs partagent une même Section
    /// (ambiguïté sinon, y compris en VoiceOver).
    var showsLabel: Bool = true

    init(label: String, placeholder: String = "Choisir…", options: [(Value, String)], selection: Binding<Value?>, disabled: Bool = false, required: Bool = false, showsLabel: Bool = true) {
        self.label = label
        self.placeholder = placeholder
        self.options = options
        self._selection = selection
        self.disabled = disabled
        self.required = required
        self.showsLabel = showsLabel
    }

    init(label: String, options: [(Value, String)], selection: Binding<Value>, disabled: Bool = false, required: Bool = false, showsLabel: Bool = true) {
        self.label = label
        self.placeholder = ""
        self.options = options
        self._selection = Binding(
            get: { selection.wrappedValue },
            set: { if let newValue = $0 { selection.wrappedValue = newValue } }
        )
        self.disabled = disabled
        self.required = required
        self.showsLabel = showsLabel
    }

    private var currentLabel: String? {
        guard let selection else { return nil }
        return options.first { $0.value == selection }?.label
    }

    @State private var isPresenting = false

    var body: some View {
        Button {
            isPresenting = true
        } label: {
            HStack {
                if showsLabel {
                    Group {
                        if required {
                            Text(label) + Text(" *").foregroundStyle(AppTheme.accent)
                        } else {
                            Text(label)
                        }
                    }
                    .foregroundStyle(disabled ? AppTheme.textSecondary.opacity(0.5) : AppTheme.textPrimary)
                    Spacer()
                }
                Text(currentLabel ?? placeholder)
                    .foregroundStyle(currentLabel == nil ? AppTheme.placeholder : AppTheme.textPrimary)
                if !showsLabel {
                    Spacer()
                }
                Image(systemName: "chevron.down")
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.textSecondary.opacity(disabled ? 0.5 : 1))
            }
            .contentShape(Rectangle())
        }
        .disabled(disabled)
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresenting) {
            OptionsSheet(title: label, options: options, selection: selection) { value in
                selection = value
                isPresenting = false
            }
        }
    }
}

/// Feuille qui monte du bas avec toutes les options visibles — remplace le menu déroulant de
/// `AppMenuField` (options cachées, plusieurs touches, hors de portée du pouce). Un tap choisit
/// et ferme. Hauteur unique ajustée au nombre d'options (plafonnée, la liste défile au-delà) : pas de
/// grand format extensible qui laisserait un grand vide sous les options.
private struct OptionsSheet<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, label: String)]
    let selection: Value?
    let onSelect: (Value) -> Void

    private var detents: Set<PresentationDetent> {
        return [.height(min(CGFloat(options.count) * 52 + 72, 620))]
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
                .padding(.top, 20)
                .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                        if index > 0 { Divider().overlay(AppTheme.border) }
                        Button {
                            onSelect(option.value)
                        } label: {
                            HStack {
                                Text(option.label)
                                    .foregroundStyle(AppTheme.textPrimary)
                                Spacer()
                                if selection == option.value {
                                    Image(systemName: "checkmark")
                                        .font(.app(size: 14, weight: .semibold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                            }
                            .frame(minHeight: 52)
                            .padding(.horizontal, 20)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .background(AppTheme.background)
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}

/// Segmented control réutilisable aux couleurs de l'app (pilule orange pleine sur la sélection)
/// — remplace le `Picker(.segmented)` natif gris partout où un choix à 2-3 options apparaît dans
/// un formulaire, pour un rendu identique sur tout l'app plutôt qu'un mix natif/custom.
struct AppSegmentedControl<Item: Hashable>: View {
    let options: [(value: Item, label: String)]
    @Binding var selection: Item

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.value) { option in
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(.app(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(selection == option.value ? .white : AppTheme.textSecondary)
                        .background(selection == option.value ? AppTheme.accent : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(AppTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AppTheme.border, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Couleur commune à tous les labels de formulaire (headers de Section, légendes au-dessus des
/// champs, labels de Picker/LabeledContent) — un seul gris plus foncé que le gris système par
/// défaut, pour rester lisible sur le fond crème, et surtout identique que le champ soit
/// obligatoire ou non (seul l'astérisque change).
private let formLabelColor = AppTheme.formLabel

/// Header de `Section` standard — remplace `Section("X")` pour garantir la même couleur/poids
/// sur tous les formulaires plutôt que de dépendre du style natif (qui variait). `required`
/// ajoute un astérisque orange après le texte.
func formSectionHeader(_ text: String, required: Bool = false) -> some View {
    Group {
        if required {
            Text(text) + Text(" *").foregroundStyle(AppTheme.accent)
        } else {
            Text(text)
        }
    }
    .font(.app(size: 12, weight: .semibold))
    .foregroundStyle(formLabelColor)
    .textCase(.uppercase)
}

/// Label de `Picker`/`LabeledContent` (texte normal, pas de transformation) avec astérisque
/// orange optionnel.
func fieldLabel(_ text: String, required: Bool = false) -> Text {
    required ? Text(text) + Text(" *").foregroundStyle(AppTheme.accent) : Text(text)
}

/// Légende (13pt) au-dessus d'un `TextField`, même couleur que les headers de Section, avec
/// astérisque orange optionnel.
func fieldCaption(_ text: String, required: Bool = false) -> some View {
    Group {
        if required {
            Text(text) + Text(" *").foregroundStyle(AppTheme.accent)
        } else {
            Text(text)
        }
    }
    .font(.app(size: 13))
    .foregroundStyle(formLabelColor)
}

/// Design system "Genki" — fond blanc cassé neutre, cartes blanches, accent orange (repris du
/// logo) + secondaire vert profond pour les statuts positifs. En mode sombre : fond noir pur,
/// accent inchangé ; l'app suit l'apparence de l'iPhone.
extension Font {
    /// Équivalent de `.system(size:)` avec le facteur global `AppTheme.fontScale` appliqué.
    static func app(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: (size * AppTheme.fontScale * 2).rounded() / 2, weight: weight, design: design)
    }
}

enum AppTheme {
    /// Facteur appliqué à toutes les tailles de police fixes de l'app (via `Font.app`) — un seul
    /// réglage pour agrandir ou réduire tout le texte uniformément.
    static let fontScale: CGFloat = 1.15

    static let background = Color(light: "FAFAF8", dark: "000000")
    static let surface = Color(light: "FFFFFF", dark: "1C1B1A")
    static let border = Color(light: "E7E4DC", dark: "302E2C")
    /// Barre de progression d'un objectif (et « Atteint ») : vert, distinct des actions orange.
    static let progressFill = Color(light: "3F7A4D", dark: "6DBE85")
    /// Objectif non atteint sur un programme terminé : rouge doux, distinct de l'orange des actions.
    static let negativeText = Color(light: "B8453A", dark: "F0988C")
    static let negativeFill = Color(light: "D0584A", dark: "E88A7E")
    static let accent = Color(hex: "E8703A")
    static let secondary = Color(light: "2B6E63", dark: "5FB8A8")
    /// Vert plein sous un contenu blanc : reste foncé dans les deux modes.
    static let secondaryFill = Color(hex: "2B6E63")
    static let textPrimary = Color(light: "2A2521", dark: "F4F2EF")
    static let textSecondary = Color(light: "8A7A6C", dark: "948E87")

    static let sectionLabel = Color(light: "6B5D50", dark: "B3ABA3")
    static let formLabel = Color(light: "4A4038", dark: "C9C3BC")
    static let placeholder = Color(light: "B4AFA6", dark: "6E6963")
    static let inactive = Color(light: "D8D4C8", dark: "4A4642")
    static let neutralFill = Color(light: "EFECE5", dark: "2C2A28")
    static let toastBackground = Color(light: "2A2521", dark: "3A3633")

    /// Fonds teintés et textes posés dessus : le texte s'éclaircit en sombre pour rester lisible.
    static let accentOnTint = Color(light: "B4511F", dark: "FFB48F")
    static let coralText = Color(light: "993C1D", dark: "F0997B")
    static let successTint = Color(light: "E1F5EE", dark: "123329")
    static let successText = Color(light: "0F6E56", dark: "7FD0BF")
    static let warningTint = Color(light: "FAEEDA", dark: "38290F")
    static let warningText = Color(light: "854F0B", dark: "F2C25B")
    static let dangerTint = Color(light: "FAECE7", dark: "3B1E17")
    static let dangerText = Color(light: "A32D2D", dark: "F09595")
    static let yellowText = Color(light: "8A6D00", dark: "F2D060")

    static let wakeIcon = Color(light: "C98A12", dark: "F2C25B")
    static let wakeTint = Color(light: "FDEFD3", dark: "38290F")
    static let bedIcon = Color(light: "5B55B0", dark: "A9A3F0")
    static let bedTint = Color(light: "E8E6F7", dark: "25233F")

    static let sectionSpacing: CGFloat = 24
    static let cardRadius: CGFloat = 14
    static let cardPadding: CGFloat = 14
    static let buttonRadius: CGFloat = 11

    enum Font {
        static let statValue = SwiftUI.Font.app(size: 26, weight: .semibold, design: .rounded)
        static let statLabel = SwiftUI.Font.app(size: 12, weight: .medium)
        static let cardTitle = SwiftUI.Font.app(size: 16, weight: .semibold)
        static let sectionHeader = SwiftUI.Font.app(size: 12, weight: .semibold)
    }
}

/// « + Ajouter » : en pastille sur les lignes vides du sommeil (`filled`), en simple texte accentué
/// dans les en-têtes de section — toujours la même action, au même endroit, avec son libellé.
struct AddPill: View {
    var title = "Ajouter"
    var filled = true

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "plus")
                .font(.app(size: 12, weight: .bold))
            Text(title)
                .font(.app(size: 13, weight: .semibold))
        }
        .foregroundStyle(filled ? AppTheme.accentOnTint : AppTheme.accent)
        .padding(.horizontal, filled ? 12 : 0)
        .padding(.vertical, filled ? 6 : 0)
        .background(filled ? AppTheme.accent.opacity(0.12) : Color.clear)
        .clipShape(Capsule())
    }
}

/// Titre de section + son contenu, resserrés (8 pt) pour se lire comme un groupe ; à placer dans un
/// conteneur qui sépare les sections de `AppTheme.sectionSpacing`.
struct SectionGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
    }
}

extension View {
    /// Ligne de `List` sans fond ni séparateur, pour y poser nos propres cartes/boutons tels quels
    /// (la marge horizontale vient de `.contentMargins` sur la liste). `top` remplace l'espacement
    /// qu'avait la VStack.
    func plainListRow(top: CGFloat = 12) -> some View {
        self
            .listRowInsets(EdgeInsets(top: top, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// Style de carte réutilisable : fond blanc, bordure fine, coin arrondi — remplace le style
/// "réglages iOS" par défaut des List/Form.
struct AppCard<Content: View>: View {
    /// Surcharge du padding vertical, pour une carte dont les lignes gèrent déjà leur propre marge.
    var verticalPadding: CGFloat?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .padding(.horizontal, AppTheme.cardPadding)
        .padding(.vertical, verticalPadding ?? AppTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardRadius)
                .stroke(AppTheme.border, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardRadius))
    }
}

/// Styles de bouton partagés — un seul rayon de coin (`AppTheme.buttonRadius`) pour tous les
/// boutons "boîte" de l'app, qui divergeaient auparavant selon l'écran (pilule, 8, 9, 10, 12, 14).
extension View {
    /// Action principale pleine largeur d'un écran ou d'une carte (fond orange).
    func primaryButtonStyle() -> some View {
        self
            .font(.app(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(.white)
            .background(AppTheme.accent)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.buttonRadius))
    }

    /// Action secondaire pleine largeur (contour gris, fond blanc) — même rayon que la primaire.
    func secondaryButtonStyle() -> some View {
        self
            .font(.app(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(AppTheme.textPrimary)
            .background(AppTheme.surface)
            .overlay(RoundedRectangle(cornerRadius: AppTheme.buttonRadius).stroke(AppTheme.border, lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.buttonRadius))
    }

    /// Action secondaire pleine largeur en contour accent (pas de fond) — variante de
    /// `secondaryButtonStyle` pour les actions qui restent dans le thème orange plutôt que neutre.
    func accentOutlineButtonStyle() -> some View {
        self
            .font(.app(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(AppTheme.accent)
            .overlay(RoundedRectangle(cornerRadius: AppTheme.buttonRadius).stroke(AppTheme.accent, lineWidth: 1.5))
    }

    /// Action rapide compacte intégrée dans une ligne existante (pas pleine largeur) — même rayon
    /// que les boutons pleine largeur, tailles réglables selon le contexte.
    func compactAccentButtonStyle(fontSize: CGFloat = 13, verticalPadding: CGFloat = 9, horizontalPadding: CGFloat = 16) -> some View {
        self
            .font(.app(size: fontSize, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(AppTheme.accent)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.buttonRadius))
    }
}

/// Couleur distincte par groupe musculaire, pour identifier un exercice au premier coup d'œil.
enum MuscleGroupStyle {
    static let order = ["Abdos", "Biceps", "Dos", "Épaules", "Jambes", "Pectoraux", "Triceps"]

    static func color(for group: String) -> Color {
        switch group {
        case "Épaules": return .orange
        case "Pectoraux": return .pink
        case "Triceps": return .purple
        case "Dos": return .blue
        case "Biceps": return .indigo
        case "Jambes": return .green
        case "Abdos": return .brown
        default: return .gray
        }
    }
}

/// Enchaîne des vues (typiquement des badges) avec retour à la ligne automatique — pour les listes
/// de tags de longueur variable (qualités d'un cycle, etc.) où un `HStack` déborderait.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentRowWidth: CGFloat = 0
        var totalHeight: CGFloat = 0
        var currentRowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentRowWidth + size.width > maxWidth, currentRowWidth > 0 {
                totalHeight += currentRowHeight + spacing
                currentRowWidth = 0
                currentRowHeight = 0
            }
            currentRowWidth += size.width + spacing
            currentRowHeight = max(currentRowHeight, size.height)
        }
        totalHeight += currentRowHeight
        return CGSize(width: maxWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var currentRowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += currentRowHeight + spacing
                currentRowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            currentRowHeight = max(currentRowHeight, size.height)
        }
    }
}

/// Tag coloré pour un groupe musculaire (fond teinté + texte de la même teinte, comme le reste du thème).
struct MuscleGroupTag: View {
    let group: String

    var body: some View {
        let color = MuscleGroupStyle.color(for: group)
        Text(group)
            .font(.app(size: 11, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

/// Tuile chiffre : libellé discret + grande valeur + cible optionnelle, façon "Masse grasse 20,0% → 15,0%".
struct StatTile: View {
    let label: String
    let value: String
    var target: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(AppTheme.Font.statLabel)
                .foregroundStyle(AppTheme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(value)
                    .font(AppTheme.Font.statValue)
                    .foregroundStyle(AppTheme.textPrimary)
                if let target {
                    Text("→ \(target)")
                        .font(.app(size: 12, weight: .medium))
                        .foregroundStyle(AppTheme.accent)
                }
            }
        }
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(AppTheme.Font.sectionHeader)
            .tracking(0.6)
            .foregroundStyle(AppTheme.sectionLabel)
            .padding(.horizontal, 4)
    }
}

/// Applique les couleurs de fond de liste/nav/tab bar du thème sur toute l'app.
enum AppAppearance {
    static func apply() {
        let bg = UIColor(AppTheme.background)
        let surface = UIColor(AppTheme.surface)
        let accent = UIColor(AppTheme.accent)

        UITableView.appearance().backgroundColor = bg
        UICollectionView.appearance().backgroundColor = bg
        UITableView.appearance().separatorColor = UIColor(AppTheme.border)
        UITableViewCell.appearance().backgroundColor = surface

        // Depuis iOS 26 les barres de navigation/onglets sont gérées par le système (verre liquide) :
        // y forcer une apparence opaque supprime les grands titres et casse les marges.
        if #available(iOS 26, *) { return }

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = bg
        navAppearance.shadowColor = .clear
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor(AppTheme.textPrimary)]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor(AppTheme.textPrimary)]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = accent

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = surface
        tabAppearance.shadowColor = UIColor(AppTheme.border)
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        UITabBar.appearance().tintColor = accent
        UITabBar.appearance().unselectedItemTintColor = UIColor(AppTheme.textSecondary)
    }
}

/// Libellé d'en-tête de liste dépliable : texte à gauche, chevron à droite (bas = fermé, haut =
/// ouvert), toute la largeur de la ligne est touchable. À mettre dans le `label` d'un `Button`.
struct CollapsibleHeaderLabel<Content: View>: View {
    let isExpanded: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack {
            content()
            Spacer(minLength: 8)
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(.app(size: 11, weight: .semibold))
                .foregroundStyle(AppTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Tag de statut d'un programme ou d'un cycle : À venir bleu, En cours vert, Terminé gris
/// (l'orange reste réservé aux actions).
struct ProgramStatusTag: View {
    let status: ProgramStatus

    var body: some View {
        let (text, fill): (Color, Color) = {
            switch status {
            case .aVenir: return (Color(light: "3A5F95", dark: "9DBBE8"), Color(light: "E3ECF8", dark: "22314A"))
            case .enCours: return (Color(light: "2F6B3B", dark: "9BD3A6"), Color(light: "E3F1E4", dark: "223A27"))
            case .termine: return (Color(light: "6B6259", dark: "B5ADA3"), Color(light: "EDEAE5", dark: "33302C"))
            }
        }()
        Text(status.rawValue)
            .font(.app(size: 11, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(fill)
            .foregroundStyle(text)
            .clipShape(Capsule())
    }
}
