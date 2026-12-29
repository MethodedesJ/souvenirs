import SwiftUI

extension Color {
    static let fond = duo(0xFFFFFF, 0x000000)
    static let panneau = duo(0xF2F4F6, 0x1C1D20)
    static let texte = duo(0x16181B, 0xF5F5F7)
    static let texteSecondaire = duo(0x5C636B, 0xA2A7AE)
    static let trait = duo(0xDDE1E5, 0x2C2F33)
    static let accent = duo(0x2A3FA8, 0xFFDD94)
    static let surAccent = duo(0xFFFFFF, 0x2B1F00)
    static let film = duo(0xFF3B47, 0xFF3B47)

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
