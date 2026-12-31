import Foundation
import SwiftData

/// Indicateur chiffrable disponible pour un objectif de programme — réunit les métriques déjà
/// suivies ailleurs dans l'app (masse grasse/poids/VO2max + mensurations), sans les recoupler au
/// Cycle 1 existant.
enum ObjectiveMetricType: String, Codable, CaseIterable, Identifiable {
    case masseGrasse = "Masse grasse"
    case poids = "Poids"
    case vo2max = "VO2max"
    case tourDeTaille = "Tour de taille"
    case tourDeHanches = "Tour de hanches"
    case tourDEpaules = "Tour d'épaules"
    case tourDeBiceps = "Tour de biceps"
    case tourDeMollet = "Tour de mollet"
    case tourDePecs = "Tour de pecs"
    case tourDeCuisse = "Tour de cuisse"
    case nombreDePas = "Nombre de pas"
    case autre = "Autre"

    var id: String { rawValue }

    var unit: String {
        switch self {
        case .masseGrasse: return "%"
        case .poids: return "kg"
        case .vo2max: return "ml/kg/min"
        case .nombreDePas: return "pas/jour"
        case .autre: return ""
        default: return "cm"
        }
    }
}

enum ObjectiveMode: String, Codable, CaseIterable, Identifiable {
    case progression = "Progression"
    case maintien = "Maintien"

    var id: String { rawValue }
}

enum ObjectiveCategory: String, Codable, Identifiable {
    case principal = "Principal"
    case indicateur = "Indicateur"

    var id: String { rawValue }
}

/// Réponse à un objectif oui / non (texte libre). Absente tant qu'on n'a pas répondu.
enum ObjectiveOutcome: String, Codable {
    case atteint = "Atteint"
    case nonAtteint = "Pas atteint"
}

/// Un objectif chiffré ou texte libre — soit un objectif/indicateur de programme (avec
/// principal/indicateur distincts), soit un jalon de cycle (liste plate, `category` non utilisée).
@Model
final class ProgramObjective {
    var id: UUID
    var category: ObjectiveCategory
    var isMeasurable: Bool
    var freeText: String?
    private var metricTypeRaw: String?
    var customMetricName: String?
    var customUnit: String?
    var mode: ObjectiveMode?
    var startValue: Double?
    var targetValue: Double?
    var order: Int
    private var outcomeRaw: String?
    var outcomeDate: Date?

    var program: TrainingProgram?
    var cycle: Cycle?

    var metricType: ObjectiveMetricType? {
        get { metricTypeRaw.flatMap(ObjectiveMetricType.init(rawValue:)) }
        set { metricTypeRaw = newValue?.rawValue }
    }

    var outcome: ObjectiveOutcome? {
        outcomeRaw.flatMap(ObjectiveOutcome.init(rawValue:))
    }

    /// Enregistre la réponse (ou l'efface avec nil) en gardant la date du jour où on a répondu.
    func setOutcome(_ newValue: ObjectiveOutcome?, on date: Date = .now) {
        outcomeRaw = newValue?.rawValue
        outcomeDate = newValue == nil ? nil : date
    }

    /// Mesure de l'historique (`BodyMeasurementEntry`) qui alimente cet objectif, s'il y en a une :
    /// ni les pas (saisis au point hebdomadaire) ni les mesures « Autre » n'y sont enregistrés.
    var trackedMetric: ObjectiveMetricType? {
        guard isMeasurable, let metricType, metricType != .autre, metricType != .nombreDePas else { return nil }
        return metricType
    }

    var unitLabel: String { metricUnit }

    /// Objectif atteint ? Oui / non : réponse « Atteint ». Chiffré : la dernière mesure retenue a
    /// rejoint ou dépassé la cible dans le sens du départ vers la cible (maintien : exactement la
    /// cible). Sans mesure possible (pas, « Autre ») ou sans mesure, jamais atteint.
    func isAchieved(latestValue: Double?) -> Bool {
        guard isMeasurable else { return outcome == .atteint }
        guard trackedMetric != nil, let latestValue, let targetValue, let mode else { return false }
        switch mode {
        case .maintien:
            return latestValue == targetValue
        case .progression:
            guard let startValue, startValue != targetValue else { return false }
            return targetValue > startValue ? latestValue >= targetValue : latestValue <= targetValue
        }
    }

    private var metricName: String {
        metricType == .autre ? (customMetricName ?? "Autre") : (metricType?.rawValue ?? "")
    }

    private var metricUnit: String {
        metricType == .autre ? (customUnit ?? "") : (metricType?.unit ?? "")
    }

    init(
        category: ObjectiveCategory,
        isMeasurable: Bool,
        freeText: String? = nil,
        metricType: ObjectiveMetricType? = nil,
        customMetricName: String? = nil,
        customUnit: String? = nil,
        mode: ObjectiveMode? = nil,
        startValue: Double? = nil,
        targetValue: Double? = nil,
        order: Int = 0
    ) {
        self.id = UUID()
        self.category = category
        self.isMeasurable = isMeasurable
        self.freeText = freeText
        self.metricTypeRaw = metricType?.rawValue
        self.customMetricName = customMetricName
        self.customUnit = customUnit
        self.mode = mode
        self.startValue = startValue
        self.targetValue = targetValue
        self.order = order
    }

    /// Nom seul (sans la valeur cible) — pour un affichage compact façon badge/tag.
    var name: String {
        isMeasurable ? metricName : (freeText ?? "")
    }

    /// Valeur compacte pour une ligne de liste : "20 → 15 %", "51 → 54", "maintien 102 cm". Nil pour
    /// un objectif en texte libre ou sans cible. Pas d'unité pour la VO2max (le nom la porte déjà).
    var compactValue: String? {
        guard isMeasurable, let mode, let targetValue else { return nil }
        let unit: String = {
            if metricType == .vo2max { return "" }
            return metricUnit.isEmpty ? "" : " \(metricUnit)"
        }()
        switch mode {
        case .progression:
            let start = startValue.map { $0.formatted() } ?? "?"
            return "\(start) → \(targetValue.formatted())\(unit)"
        case .maintien:
            return "maintien \(targetValue.formatted())\(unit)"
        }
    }

    /// Résumé lisible : "Masse grasse : Passer de 20% à 15%", "Pecs : maintenir 102cm", ou le texte libre.
    var summary: String {
        guard isMeasurable, let mode, let targetValue else {
            return freeText ?? ""
        }
        switch mode {
        case .progression:
            let start = startValue.map { "\($0.formatted())\(metricUnit)" } ?? "?"
            return "\(metricName) : Passer de \(start) à \(targetValue.formatted())\(metricUnit)"
        case .maintien:
            return "\(metricName) : maintenir \(targetValue.formatted())\(metricUnit)"
        }
    }
}
