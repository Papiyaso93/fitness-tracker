import Foundation
import SwiftData

/// Export complet écrit juste avant une mise à jour par import, consultable dans l'app Fichiers
/// (Sur mon iPhone > Genki > Sauvegardes).
enum PreUpdateBackup {
    @discardableResult
    static func write(context: ModelContext) throws -> URL {
        let data = try BilanExportBuilder.encodeJSON(BilanExportBuilder.build(context: context))
        let folder = URL.documentsDirectory.appending(path: "Sauvegardes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let url = folder.appending(path: "avant-mise-a-jour-\(formatter.string(from: .now)).json")
        try data.write(to: url, options: .atomic)
        return url
    }
}
