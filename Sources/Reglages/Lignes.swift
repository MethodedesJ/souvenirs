import SwiftUI

/// Le nom à gauche, la valeur et le « ? » à droite. En très grand texte, la valeur passe dessous.
struct Rangee<Valeur: View>: View {
    let titre: String
    let explication: String
    let expliquer: (Message) -> Void
    @ViewBuilder let valeur: Valeur
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        let disposition = tailleTexte.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        HStack(spacing: 8) {
            disposition {
                Text(titre).foregroundStyle(Color.texte).frame(maxWidth: .infinity, alignment: .leading)
                valeur
            }
            Button { expliquer(Message(titre: titre, texte: explication)) } label: {
                Text("?").font(.subheadline.weight(.semibold)).foregroundStyle(Color.texte)
                    .frame(width: 26, height: 26).overlay { Circle().strokeBorder(Color.texteSecondaire) }
                    .frame(width: 44, height: 44).contentShape(.rect)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .accessibilityLabel("Explication : \(titre)")
            .padding(.trailing, -9)
        }
        .frame(minHeight: 52)
    }
}

struct Curseur: View {
    let titre: String
    let explication: String
    let expliquer: (Message) -> Void
    let valeur: Int
    let bornes: ClosedRange<Int>
    let nom: (Int) -> String
    let fixer: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rangee(titre: titre, explication: explication, expliquer: expliquer) {
                Text(nom(valeur)).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Color.texte).accessibilityHidden(true)
            }
            // Sans `step`, qui dessinerait une graduation par cran : l'arrondi se fait ici.
            Slider(value: Binding { Double(valeur) } set: { nouvelle in
                let arrondie = Int(nouvelle.rounded())
                if arrondie != valeur { fixer(arrondie) }
            }, in: Double(bornes.lowerBound)...Double(bornes.upperBound))
            .tint(Color.accent)
            .padding(.bottom, 12)
            .accessibilityLabel(titre)
            .accessibilityValue(nom(valeur))
            .accessibilityAdjustableAction { sens in
                let voulue = valeur + (sens == .increment ? 1 : -1)
                if bornes.contains(voulue) { fixer(voulue) }
            }
        }
    }
}

/// La valeur d'une ligne, à toucher pour la changer.
struct Pastille: View {
    let texte: String
    let symbole: String

    var body: some View {
        HStack(spacing: 6) {
            Text(texte)
            Image(systemName: symbole).font(.caption2.weight(.semibold))
        }
        .font(.subheadline).foregroundStyle(Color.texte)
        .padding(.horizontal, 10).frame(minHeight: 36)
        .background(Color.panneau, in: .rect(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.trait) }
        .frame(minHeight: 44).contentShape(.rect)
    }
}
