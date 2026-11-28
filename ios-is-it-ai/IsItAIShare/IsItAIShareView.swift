import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

@Observable
final class ShareCheckModel {
    enum Phase {
        case loading
        case done(CheckRecord, UIImage?)
        case failed(String)
    }

    var phase: Phase = .loading
    private let context: NSExtensionContext?

    init(context: NSExtensionContext?) {
        self.context = context
    }

    func run() async {
        guard let data = await loadImageData() else {
            phase = .failed("Share a photo or video to check it.")
            return
        }
        do {
            let record = try await CheckEngine.check(imageData: data, source: .share)
            let image = UIImage(contentsOfFile: HistoryRepository.imageURL(for: record).path)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) {
                phase = .done(record, image)
            }
            Haptics.verdict(record.verdict)
        } catch {
            phase = .failed((error as? LocalizedError)?.errorDescription ?? "Something went wrong.")
            Haptics.failure()
        }
    }

    func close() {
        context?.completeRequest(returningItems: nil)
    }

    private func loadImageData() async -> Data? {
        let providers = (context?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
               let data = try? await loadData(provider, type: .image) {
                return data
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier),
               let data = try? await loadVideoFrame(provider) {
                return data
            }
        }
        return nil
    }

    private func loadData(_ provider: NSItemProvider, type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadDataRepresentation(for: type) { data, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? CheckError.unreadableImage)
                }
            }
        }
    }

    private func loadVideoFrame(_ provider: NSItemProvider) async throws -> Data {
        let url: URL = try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadFileRepresentation(for: .movie) { url, _, error in
                guard let url else {
                    continuation.resume(throwing: error ?? CheckError.unreadableImage)
                    return
                }
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
                do {
                    try FileManager.default.copyItem(at: url, to: copy)
                    continuation.resume(returning: copy)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let duration = try await asset.load(.duration)
        let time = CMTime(seconds: max(0, duration.seconds / 2), preferredTimescale: 600)
        let (cgImage, _) = try await generator.image(at: time)
        guard let data = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.9) else {
            throw CheckError.unreadableImage
        }
        return data
    }
}

struct ShareView: View {
    @State private var model: ShareCheckModel
    @State private var consented = UploadConsent.accepted

    init(extensionContext: NSExtensionContext?) {
        _model = State(initialValue: ShareCheckModel(context: extensionContext))
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            VStack(spacing: 22) {
                HStack {
                    Label("Is it AI?", systemImage: "eye.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Button("Done") { model.close() }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
                Spacer(minLength: 0)
                if consented { content } else { consentCard }
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
        .task { if consented { await model.run() } }
    }

    /// App Review 5.1.1: the extension uploads too, so it asks with the recipient named.
    private var consentCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.and.arrow.up.fill")
                .font(.system(size: 34, weight: .black))
                .foregroundStyle(Palette.text)
                .frame(width: 64, height: 64)
                .background(Palette.surfaceRaised, in: .rect(cornerRadius: 18))
            Text("Send to the detector?")
                .font(.system(size: 26, weight: .black))
                .foregroundStyle(Palette.text)
            Text("Checking sends this image to Hive AI's detection service and shows the verdict. Nothing else is shared, and your History stays on this iPhone.")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                UploadConsent.accept()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { consented = true }
                Task { await model.run() }
            } label: {
                Label("Allow & check", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Palette.canvas)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.text, in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .background(Palette.surfaceRaised.opacity(0.7), in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Palette.text)
                Text("Checking…")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(Palette.text)
            }
        case .failed(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Palette.textSecondary)
                Text(message)
                    .font(.system(size: 17, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.text)
            }
        case .done(let record, let image):
            VStack(spacing: 20) {
                ZStack(alignment: .topTrailing) {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 280)
                            .clipShape(.rect(cornerRadius: 18))
                    }
                    VerdictStampView(text: record.verdict.stamp, color: record.verdict.color, fontSize: 22)
                        .offset(x: 10, y: -10)
                        .transition(.scale(scale: 2.5).combined(with: .opacity))
                }
                HStack(spacing: 16) {
                    ConfidenceRingView(progress: record.shownConfidence, color: record.verdict.color, lineWidth: 7) {
                        if record.verdict == .unclear {
                            Image(systemName: record.verdict.symbol)
                                .font(.system(size: 24, weight: .black))
                                .foregroundStyle(record.verdict.color)
                        } else {
                            Text("\(record.shownPercent)%")
                                .font(.system(size: 17, weight: .heavy).monospacedDigit())
                                .foregroundStyle(record.verdict.color)
                        }
                    }
                    .frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.displayTitle)
                            .font(.system(size: 26, weight: .black))
                            .foregroundStyle(record.verdict.color)
                        if record.verdict == .unclear {
                            Text("Not sure about this one. Share it again to retry.")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Palette.textSecondary)
                        } else if let tool = record.likelyTool {
                            Text("Likely made with \(tool)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
