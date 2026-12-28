import Photos
import UIKit

protocol CopiePhotos: Sendable {
    func enregistrer(_ fichier: URL, video: Bool, prisLe: Date) async throws
}

enum ErreurPhotos: Error { case refuse }

/// L'album « Souvenirs » de Photos. Créer un album exige l'accès complet, pas le simple ajout.
struct AlbumPhotos: CopiePhotos {
    private static let nom = "Souvenirs"

    static var refuse: Bool { [.denied, .restricted].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    func enregistrer(_ fichier: URL, video: Bool, prisLe: Date) async throws {
        let acces = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard acces == .authorized || acces == .limited else { throw ErreurPhotos.refuse }
        try await enArrierePlan {
            // Accès limité : iOS cache les albums, la copie arrive dans la photothèque seule.
            let album = try await acces == .authorized ? self.album() : nil
            try await PHPhotoLibrary.shared().performChanges {
                let ajout = PHAssetCreationRequest.forAsset()
                ajout.addResource(with: video ? .video : .photo, fileURL: fichier, options: nil)
                ajout.creationDate = prisLe
                if let album, let place = ajout.placeholderForCreatedAsset {
                    PHAssetCollectionChangeRequest(for: album)?.addAssets([place] as NSArray)
                }
            }
        }
    }

    private func album() async throws -> PHAssetCollection? {
        if let existant = trouver() { return existant }
        try await PHPhotoLibrary.shared().performChanges {
            _ = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: Self.nom)
        }
        return trouver()
    }

    private func trouver() -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", Self.nom)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
    }
}

/// Laisse finir une écriture quand l'app passe à l'arrière-plan. `expiration` prévient qu'iOS n'attend plus.
@MainActor
func enArrierePlan<T: Sendable>(expiration: @escaping @MainActor @Sendable () -> Void = {}, _ corps: @Sendable () async throws -> T) async rethrows -> T {
    let tache = TacheDeFond(expiration)
    defer { tache.finir() }
    return try await corps()
}

@MainActor
private final class TacheDeFond {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ expiration: @escaping @MainActor @Sendable () -> Void) {
        id = UIApplication.shared.beginBackgroundTask { [weak self] in
            expiration()
            self?.finir()
        }
    }

    func finir() {
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
