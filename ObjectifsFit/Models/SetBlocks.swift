import Foundation

/// Dropsets et supersets sont stockés comme plusieurs `PlannedSetEntry` (un par palier ou par
/// exercice) partageant un même `groupId`, horodatés à une seconde d'écart pour garder leur
/// ordre, y compris après un export/import (les dates ISO 8601 sont tronquées à la seconde).
extension PlannedSetEntry {
    /// Exercice et mode font partie de la clé : d'anciennes séries liées à la main avec des
    /// exercices différents restent affichées et comptées séparément.
    var dropsetKey: String? {
        guard technique == .dropset, let groupId else { return nil }
        return "\(groupId.uuidString)|\(exerciseName)|\(resistanceMode.rawValue)"
    }

    /// Ce qui réunit des entrées sur une même ligne de la séance.
    var blockKey: String? {
        if technique == .superset, let groupId { return "\(groupId.uuidString)|superset" }
        return dropsetKey
    }
}

extension Array where Element == PlannedSetEntry {
    /// Les séries telles qu'on les compte dans les statistiques : un dropset vaut une seule série,
    /// représentée par son premier palier (le plus lourd). Le tonnage, lui, se calcule sur
    /// l'ensemble des entrées.
    var countedAsSets: [PlannedSetEntry] {
        var firstSteps: [String: PlannedSetEntry] = [:]
        for entry in self {
            guard let key = entry.dropsetKey else { continue }
            if let current = firstSteps[key], current.date <= entry.date { continue }
            firstSteps[key] = entry
        }
        return filter { entry in
            guard let key = entry.dropsetKey else { return true }
            return firstSteps[key]?.id == entry.id
        }
    }
}

/// Une ligne de la liste d'une séance : une série seule, un dropset ou un superset complet.
/// En superset, chaque exercice compte pour une série dans les statistiques (voir `countedAsSets`).
struct LoggedSetBlock: Identifiable {
    let entries: [PlannedSetEntry]
    var id: UUID { entries[0].id }
    /// Une entrée restée seule s'affiche et se modifie comme une série classique.
    var technique: SetTechnique { entries.count > 1 ? entries[0].technique : .normal }

    /// `entries` doit être trié par date.
    static func build(from entries: [PlannedSetEntry]) -> [LoggedSetBlock] {
        var blocks: [[PlannedSetEntry]] = []
        var indexByKey: [String: Int] = [:]
        for entry in entries {
            if let key = entry.blockKey, let index = indexByKey[key] {
                blocks[index].append(entry)
            } else {
                if let key = entry.blockKey { indexByKey[key] = blocks.count }
                blocks.append([entry])
            }
        }
        return blocks.map { LoggedSetBlock(entries: $0) }
    }

    /// "16 kg × 6 reps → 12 kg × 6 reps → 6 kg × 12 reps"
    var setChain: String {
        entries.map(\.loadAndReps).joined(separator: " → ")
    }
}

extension PlannedSetEntry {
    /// "16 kg × 6 reps", le même format pour une série seule et pour un palier de dropset. Les
    /// espaces sont insécables pour qu'une chaîne trop longue ne passe à la ligne qu'aux flèches.
    var loadAndReps: String {
        let load: String?
        switch resistanceMode {
        case .poidsLibre, .machine, .elastique:
            load = weight.map { "\(WeightFormat.string($0)) kg" } ?? "—"
        case .poidsDuCorps:
            // Le poids de corps est déjà dit par le mode.
            load = nil
        case .leste:
            // Seul le lest progresse d'une séance à l'autre.
            load = weight.map { $0 == 0 ? "Poids du corps" : "+\(WeightFormat.string($0)) kg" } ?? "—"
        }
        let text = [load, "\(reps) reps"].compactMap { $0 }.joined(separator: " × ")
        return text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}

/// Saisie décimale : le pavé numérique français produit une virgule, que `Double` refuse.
func parseDecimal(_ text: String) -> Double? {
    Double(text.replacingOccurrences(of: ",", with: "."))
}
