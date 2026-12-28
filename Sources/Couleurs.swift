import SwiftUI

extension Color {
    static let fond = duo(0xE9EFF2, 0x33121F)
    static let panneau = duo(0xFFFFFF, 0x4A1B2E)
    static let texte = duo(0x1B2A33, 0xF9E9EE)
    static let texteSecondaire = duo(0x4F606B, 0xD9B2BF)
    static let trait = duo(0xCBD6DC, 0x5A2A3E)
    static let accent = duo(0x2A3FA8, 0xFFDD94)
    static let surAccent = duo(0xFFFFFF, 0x33121F)
    static let film = duo(0xC9342A, 0xFFDD94)
    static let diapoCochee = duo(0xFFFFFF, 0xFFE6B3)
    static let diapoDecochee = duo(0xD3DDE3, 0x512437)
    /// La coche et le symbole vidéo, sur le bord d'une diapositive cochée.
    static let encreDiapo = duo(0x2A3FA8, 0x33121F)

    private static func duo(_ clair: UInt32, _ sombre: UInt32) -> Color {
        Color(uiColor: UIColor { UIColor(hexa: $0.userInterfaceStyle == .dark ? sombre : clair) })
    }
}

extension UIColor {
    convenience init(hexa: UInt32) {
        self.init(red: CGFloat(hexa >> 16 & 0xFF) / 255, green: CGFloat(hexa >> 8 & 0xFF) / 255, blue: CGFloat(hexa & 0xFF) / 255, alpha: 1)
    }
}

extension Apparence {
    /// Posé sur les fenêtres : `preferredColorScheme` ne revient pas toujours en automatique sur un écran déjà ouvert.
    @MainActor func appliquer() {
        let style: UIUserInterfaceStyle = switch self {
        case .automatique: .unspecified
        case .claire: .light
        case .sombre: .dark
        }
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}
