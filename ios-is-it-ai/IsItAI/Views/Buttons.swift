import SwiftUI

/// Solid white call-to-action.
struct PrimaryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.canvas)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Palette.text, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(PressableStyle())
    }
}

/// Raised dark secondary action.
struct SecondaryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Palette.surfaceRaised, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(PressableStyle())
    }
}
