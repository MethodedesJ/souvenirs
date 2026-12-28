import SwiftUI

struct Message: Equatable {
    var titre: String
    var texte: String
    /// Ajoute un bouton vers les réglages de l'app dans iOS.
    var reglages = false
}

/// La fenêtre du « ? » et des messages : un titre, un texte, « Compris ».
struct Fenetre: View {
    let message: Message
    let fermer: () -> Void
    @AccessibilityFocusState private var lue: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message.titre).font(.headline).accessibilityAddTraits(.isHeader).accessibilityFocused($lue)
            Text(message.texte).fixedSize(horizontal: false, vertical: true)
            if message.reglages {
                BoutonReglages().padding(.top, 8)
            }
            Button("Compris", action: fermer).buttonStyle(BoutonPlein()).padding(.top, 8)
        }
        .foregroundStyle(Color.texte)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.panneau.ignoresSafeArea())
        .overlay(alignment: .top) { Color.accent.frame(height: 2) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, fermer)
        .onAppear { lue = true }
    }
}

extension View {
    /// `visible` évite de montrer la fenêtre sur les écrans cachés dessous.
    func fenetre(_ message: Binding<Message?>, visible: Bool = true) -> some View {
        overlay(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                if visible, let contenu = message.wrappedValue {
                    Color.black.opacity(0.35).ignoresSafeArea()
                        .onTapGesture { message.wrappedValue = nil }
                        .accessibilityHidden(true)
                        .transition(.opacity)
                    Fenetre(message: contenu) { message.wrappedValue = nil }
                        .transition(.move(edge: .bottom))
                }
            }
            .animation(UIAccessibility.isReduceMotionEnabled ? nil : .snappy(duration: 0.25), value: message.wrappedValue)
        }
    }
}

struct BoutonReglages: View {
    @Environment(\.openURL) private var ouvrir
    var body: some View {
        Button("Ouvrir les Réglages") { ouvrir(URL(string: UIApplication.openSettingsURLString)!) }
            .buttonStyle(BoutonVide())
    }
}

struct BoutonPlein: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).multilineTextAlignment(.center)
            .foregroundStyle(Color.surAccent)
            .frame(maxWidth: .infinity, minHeight: 48).padding(.horizontal, 12)
            .background(Color.accent, in: .rect(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct BoutonVide: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).multilineTextAlignment(.center)
            .foregroundStyle(Color.texte)
            .frame(maxWidth: .infinity, minHeight: 48).padding(.horizontal, 12)
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.texteSecondaire) }
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Le haut d'un écran : « Fermer » à gauche, le titre au milieu, une action à droite.
struct Entete<Titre: View, Droite: View>: View {
    let fermer: () -> Void
    @ViewBuilder let titre: Titre
    @ViewBuilder let droite: Droite

    var body: some View {
        ZStack {
            titre
            HStack {
                Button("Fermer", action: fermer).frame(minHeight: 44).contentShape(.rect)
                Spacer()
                droite
            }
        }
        .foregroundStyle(Color.texte)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
