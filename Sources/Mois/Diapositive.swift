import AVFoundation
import SwiftUI

/// Un souvenir en petite diapositive : l'image, et un bord plus large en bas pour la coche et le symbole vidéo.
struct Diapositive: View {
    static let largeur = 56.0
    private static let hauteur = 66.0

    let souvenir: Souvenir
    let cochee: Bool
    let basculer: () -> Void
    let agrandir: () -> Void
    @State private var vignette: UIImage?

    var body: some View {
        VStack(spacing: 0) {
            Color.panneau
                .overlay { if let vignette { Image(uiImage: vignette).resizable().scaledToFill() } }
                .clipped()
                .opacity(cochee ? 1 : 0.4)
            HStack {
                if souvenir.estVideo { Image(systemName: "play.fill") }
                Spacer(minLength: 0)
                if cochee { Image(systemName: "checkmark").bold() }
            }
            .font(.system(size: 11))
            .foregroundStyle(cochee ? Color.encreDiapo : Color.texteSecondaire)
            .frame(height: 19)
            .padding(.horizontal, 2)
        }
        .padding([.top, .horizontal], 4)
        .frame(width: Self.largeur, height: Self.hauteur)
        .background(cochee ? Color.diapoCochee : Color.diapoDecochee, in: .rect(cornerRadius: 3))
        .contentShape(.rect)
        .onTapGesture(perform: basculer)
        .onLongPressGesture(perform: agrandir)
        .task(id: souvenir.fichier) { vignette = await Vignettes.vignette(souvenir) }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(souvenir.estVideo ? "Vidéo" : "Photo") du \(souvenir.jour.numero), \(cochee ? "cochée" : "décochée")")
        .accessibilityAction(.default, basculer)
        .accessibilityAction(named: "Voir en grand", agrandir)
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
            return (try? await generateur.image(at: .zero).image).map { UIImage(cgImage: $0) }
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
