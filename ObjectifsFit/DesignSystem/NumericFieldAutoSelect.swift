import UIKit

/// Sélectionne automatiquement tout le contenu d'un champ numérique quand on le touche, pour
/// pouvoir remplacer la valeur directement au lieu de placer le curseur devant. Installé une
/// seule fois au lancement : agit sur tous les `TextField` SwiftUI (adossés à un `UITextField`)
/// dont le clavier est numérique, sans rien changer aux champs texte.
enum NumericFieldAutoSelect {
    private static var observer: NSObjectProtocol?

    static func install() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: UITextField.textDidBeginEditingNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let field = notification.object as? UITextField else { return }
            switch field.keyboardType {
            case .numberPad, .decimalPad, .numbersAndPunctuation, .phonePad:
                // Différé d'un tour : sélectionner pendant le début d'édition est écrasé par le
                // placement du curseur sous le doigt.
                DispatchQueue.main.async {
                    field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
                }
            default:
                break
            }
        }
    }
}
