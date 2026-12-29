import AVFoundation
import SwiftUI

/// Un souvenir dans la frise : toucher l'image l'ouvre en grand, le rond la garde ou l'enlève de la vidéo.
struct Tuile: View {
    let souvenir: Souvenir
    let cochee: Bool
    let voir: () -> Void
    let basculer: () -> Void
    @State private var vignette: UIImage?

    private var nom: String { "\(souvenir.estVideo ? "vidéo" : "photo") du \(souvenir.jour.numero)" }

    var body: some View {
        Button(action: voir) {
            Color.panneau
                .overlay { if let vignette { ImagePleine(image: vignette) } }
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 10))
                .opacity(cochee ? 1 : 0.38)
                .overlay(alignment: .topLeading) {
                    if souvenir.estVideo {
                        Image(systemName: "play.fill").font(.system(size: 13)).foregroundStyle(.white).shadow(radius: 2).padding(8)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voir la \(nom)")
        .overlay(alignment: .bottomTrailing) {
            Button(action: basculer) {
                rond.frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(nom.prefix(1).uppercased())\(nom.dropFirst()), \(cochee ? "cochée" : "décochée")")
        }
        .task(id: souvenir.fichier) { vignette = await Vignettes.vignette(souvenir) }
    }

    private var rond: some View {
        Circle().fill(cochee ? Color.accent : .black.opacity(0.35))
            .overlay {
                if cochee {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.surAccent)
                } else {
                    Circle().strokeBorder(.white, lineWidth: 2)
                }
            }
            .frame(width: 22, height: 22)
    }
}

/// Remplit son cadre sans en déborder. Hors du cadre, l'image cachée prendrait les touchers des voisins.
struct ImagePleine: View {
    let image: UIImage
    var body: some View {
        Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false) }.clipped()
    }
}

/// Images réduites, lues hors de l'écran principal. Un fichier illisible donne `nil`.
enum Vignettes {
    private static let cache = NSCache<NSURL, UIImage>()

    static func vignette(_ s: Souvenir) async -> UIImage? {
        if let connue = cache.object(forKey: s.fichier as NSURL) { return connue }
        guard let image = await image(s.fichier, video: s.estVideo, cote: 300) else { return nil }
        cache.setObject(image, forKey: s.fichier as NSURL)
        return image
    }

    static func image(_ fichier: URL, video: Bool, cote: Int) async -> UIImage? {
        if video {
            let generateur = AVAssetImageGenerator(asset: AVURLAsset(url: fichier))
            generateur.appliesPreferredTrackTransform = true
            generateur.maximumSize = CGSize(width: cote, height: cote)
            // Le décodeur cale parfois quand plusieurs clips s'ouvrent à la fois : il répond à l'essai suivant.
            for _ in 0..<5 {
                do {
                    return UIImage(cgImage: try await generateur.image(at: .zero).image)
                } catch AVError.decodeFailed {
                    try? await Task.sleep(for: .milliseconds(300))
                } catch {
                    return nil
                }
            }
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: cote,
        ]
        guard let source = CGImageSourceCreateWithURL(fichier as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
