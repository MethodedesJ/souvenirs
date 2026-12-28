import SwiftUI

/// Vérifie qu'une mise à jour garde les données : un fichier et un réglage, là où vivront les souvenirs et les options.
struct Essai {
    let dossier: URL
    let reglages: UserDefaults

    func lire() -> (note: String, compteur: Int) {
        ((try? String(contentsOf: fichier, encoding: .utf8)) ?? "", reglages.integer(forKey: "essai"))
    }

    func ecrire(_ note: String) throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        try note.write(to: fichier, atomically: true, encoding: .utf8)
        reglages.set(reglages.integer(forKey: "essai") + 1, forKey: "essai")
    }

    private var fichier: URL { dossier.appending(path: "note.txt") }
}

struct EcranEssai: View {
    let essai: Essai
    @State private var note = ""
    @State private var compteur = 0
    @State private var message = ""

    var body: some View {
        Form {
            Section("Essai de mise à jour") {
                TextField("Note", text: $note)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("note")
                Button("Enregistrer", action: enregistrer)
                Text("Nombre d'enregistrements : \(compteur)")
                if !message.isEmpty { Text(message) }
            }
            Section { Text("Version \(version)") }
        }
        .onAppear { (note, compteur) = essai.lire() }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "inconnue"
    }

    private func enregistrer() {
        do {
            try essai.ecrire(note)
            compteur = essai.lire().compteur
            message = "Note enregistrée"
        } catch {
            message = "Note non enregistrée : \(error.localizedDescription)"
        }
    }
}
