import SwiftUI

@main
struct SouvenirsApp: App {
    private let essai = Essai(dossier: .applicationSupportDirectory.appending(path: "Souvenirs"), reglages: .standard)

    var body: some Scene {
        WindowGroup { EcranEssai(essai: essai) }
    }
}
