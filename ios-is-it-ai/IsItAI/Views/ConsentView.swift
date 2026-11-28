import SwiftUI

/// Shown once before anything is uploaded: what checking does, and who receives the image.
/// App Review 5.1.1 wants consent that names the recipient before the first send.
struct ConsentView: View {
    var onAccepted: () -> Void
    var onDeclined: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)
            Image(systemName: "eye.fill")
                .font(.system(size: 30, weight: .black))
                .foregroundStyle(Palette.text)
                .frame(width: 74, height: 74)
                .background(Palette.surfaceRaised, in: .rect(cornerRadius: 22))
                .accessibilityHidden(true)
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 14) {
                Text("HOW CHECKING WORKS")
                    .font(.system(size: 12, weight: .bold).monospaced())
                    .kerning(2)
                    .foregroundStyle(Palette.textSecondary)
                Text("One thing to allow")
                    .font(.system(size: 34, weight: .black))
                    .foregroundStyle(Palette.text)
                Text("To check a photo or screenshot, Is it AI? sends **just that image** to **Hive AI's detection service** over the internet, and shows you the verdict. Nothing else is uploaded.")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .tint(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    bullet("camera.viewfinder", "Only the image you check is sent — never your History, settings or device data")
                    bullet("lock.shield.fill", "Your check history stays on this iPhone")
                    bullet("bolt.fill", "The answer comes back in a few seconds")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 24)
            VStack(spacing: 6) {
                PrimaryButton(title: "Allow checking", symbol: "checkmark.circle.fill") {
                    UploadConsent.accept()
                    onAccepted()
                }
                if let onDeclined {
                    Button("Not now", action: onDeclined)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .background(ScanlineBackground(tint: Palette.text))
        .preferredColorScheme(.dark)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.text)
                .frame(width: 26, height: 26)
                .background(Palette.surfaceRaised, in: .rect(cornerRadius: 8))
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .glassCard(cornerRadius: 14)
    }
}
