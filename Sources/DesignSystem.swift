import SwiftUI

/// Système de design « iPad d'abord » : gros boutons, cartes lisibles,
/// une couleur par action (vert = simuler, rouge = arrêter, bleu = réel).
enum DS {
    static let cornerRadius: CGFloat = 16
    static let minTapHeight: CGFloat = 56
    static let panelWidth: CGFloat = 380
    static let spacing: CGFloat = 16

    static let simulateGreen = Color(red: 0.10, green: 0.62, blue: 0.30)
    static let stopRed = Color(red: 0.82, green: 0.20, blue: 0.18)
    static let realBlue = Color(red: 0.12, green: 0.38, blue: 0.80)
    static let accent = Color(red: 0.08, green: 0.45, blue: 0.72)
}

/// Bouton d'action principal : pleine largeur, 56 pt de haut minimum.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = DS.simulateGreen

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: DS.minTapHeight)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: DS.cornerRadius))
            .opacity(configuration.isPressed ? 0.75 : 1.0)
            .accessibilityAddTraits(.isButton)
    }
}

/// Bouton secondaire bordé.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(DS.accent)
            .frame(maxWidth: .infinity, minHeight: DS.minTapHeight)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: DS.cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: DS.cornerRadius)
                    .stroke(Color(.separator), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}

extension View {
    /// Fond « carte » lisible en mode clair comme en mode sombre.
    func cardStyle() -> some View {
        self
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: DS.cornerRadius))
            .shadow(color: Color.black.opacity(0.06), radius: 6, y: 2)
    }
}

/// Pastille de favori : un lieu, un toucher.
struct FavoriteChip: View {
    let name: String
    var isSelected: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill")
                .font(.caption)
            Text(name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(isSelected ? DS.accent : Color(.secondarySystemBackground))
        .foregroundStyle(isSelected ? .white : .primary)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color(.separator), lineWidth: isSelected ? 0 : 1))
    }
}
