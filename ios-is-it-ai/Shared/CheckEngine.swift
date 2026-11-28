import CoreGraphics
import Foundation
import UIKit
import WidgetKit

/// An image ready to upload, plus what Smart Crop decided.
nonisolated struct PreparedImage: @unchecked Sendable {
    /// JPEG sent to the detector (the crop when Smart Crop found one).
    let upload: Data
    /// nil when Smart Crop didn't run (normal photo, or switched off).
    let report: SmartCropReport?
    /// Decoded full screenshot, kept so History can store an outlined copy after the upload starts.
    let fullImage: CGImage?
    let isScreenshot: Bool
    var decodeMs = 0
    var cropMs = 0
    var encodeMs = 0

    var crop: CropInfo? { report?.info }
}

/// Result of a check, with the details Diagnostics wants.
nonisolated struct CheckOutcome: Sendable {
    let record: CheckRecord
    let detectorMs: Int
    let samplesRequested: Int
    let samplesUsed: Int
    /// One label per sample: the verdict title, or "Failed".
    let sampleResults: [String]
}

/// Runs a full check: prepare (with Smart Crop), ask Hive, save to History (unclear results are not saved).
nonisolated enum CheckEngine {
    /// Physical screen size in pixels (portrait), used to recognise screenshots.
    static func screenPixels() async -> CGSize {
        await MainActor.run { UIScreen.main.nativeBounds.size }
    }

    // MARK: Prepare

    static func prepare(_ data: Data, source: CheckSource, smartCrop: Bool) async throws -> PreparedImage {
        guard let imageSource = ImagePreparer.source(data) else { throw CheckError.unreadableImage }
        let screenshot: Bool
        if source == .shortcut {
            screenshot = true
        } else {
            screenshot = ImagePreparer.isScreenshot(imageSource, screenPixels: await screenPixels())
        }

        guard smartCrop, screenshot else {
            let start = ContinuousClock.now
            guard let jpeg = ImagePreparer.thumbnailJPEG(imageSource) else { throw CheckError.unreadableImage }
            var prepared = PreparedImage(upload: jpeg, report: nil, fullImage: nil, isScreenshot: screenshot)
            prepared.encodeMs = elapsedMs(since: start)
            return prepared
        }

        let decodeStart = ContinuousClock.now
        guard let full = ImagePreparer.decodeFull(imageSource) else { throw CheckError.unreadableImage }
        let decodeMs = elapsedMs(since: decodeStart)

        let cropStart = ContinuousClock.now
        let report = await SmartCrop.analyze(full)
        let cropMs = elapsedMs(since: cropStart)

        let encodeStart = ContinuousClock.now
        let rect = report.info.isCropped ? report.info.rect : nil
        guard let jpeg = ImagePreparer.jpeg(full, crop: rect) ?? ImagePreparer.jpeg(full) else {
            throw CheckError.unreadableImage
        }
        var prepared = PreparedImage(upload: jpeg, report: report, fullImage: full, isScreenshot: true)
        prepared.decodeMs = decodeMs
        prepared.cropMs = cropMs
        prepared.encodeMs = elapsedMs(since: encodeStart)
        return prepared
    }

    /// Prepares the Max Accuracy second screenshot using the first one's crop, so both look at the same spot.
    static func prepareSecond(_ data: Data, matching first: PreparedImage) async -> Data? {
        guard let imageSource = ImagePreparer.source(data) else { return nil }
        if let crop = first.crop, crop.isCropped {
            guard let full = ImagePreparer.decodeFull(imageSource) else { return nil }
            return ImagePreparer.jpeg(full, crop: crop.rect)
        }
        return ImagePreparer.thumbnailJPEG(imageSource)
    }

    // MARK: Analyze

    /// Sends one or two prepared images in parallel and averages the scores.
    static func analyze(_ prepared: PreparedImage, second: Data? = nil, source: CheckSource, save: Bool = true) async throws -> CheckOutcome {
        // Nothing leaves the phone before the user allowed it — App Review 5.1.1.
        guard UploadConsent.accepted else { throw CheckError.consentNeeded }
        let uploads = [prepared.upload] + (second.map { [$0] } ?? [])
        let start = ContinuousClock.now

        // Encode the History copy of the full screenshot while the uploads are in flight.
        let fullImage = prepared.fullImage
        let wantsHistoryCopy = save && prepared.crop?.isCropped == true
        async let historyFull: Data? = wantsHistoryCopy && fullImage != nil
            ? ImagePreparer.jpeg(fullImage!, maxDimension: ImagePreparer.historyDimension, quality: ImagePreparer.historyQuality)
            : nil

        let results: [Result<HiveResult, Error>] = await withTaskGroup(of: (Int, Result<HiveResult, Error>).self) { group in
            for (index, jpeg) in uploads.enumerated() {
                group.addTask {
                    do {
                        return (index, .success(try await HiveService().analyze(jpeg: jpeg)))
                    } catch {
                        return (index, .failure(error))
                    }
                }
            }
            var collected = [Result<HiveResult, Error>?](repeating: nil, count: uploads.count)
            for await (index, result) in group {
                collected[index] = result
            }
            return collected.map { $0 ?? .failure(CheckError.unexpectedResponse) }
        }
        let detectorMs = elapsedMs(since: start)

        let successes = results.compactMap { try? $0.get() }
        guard let averaged = HiveService.average(successes) else {
            if case .failure(let error) = results.first { throw error }
            throw CheckError.unexpectedResponse
        }

        let record = CheckRecord(
            id: UUID(),
            date: Date(),
            verdict: averaged.verdict,
            confidence: averaged.confidence,
            aiScore: averaged.aiScore,
            deepfakeScore: averaged.deepfakeScore,
            likelyTool: averaged.likelyTool,
            source: source,
            crop: prepared.crop,
            samples: uploads.count > 1 ? successes.count : nil
        )
        let fullData = await historyFull
        if save, record.verdict != .unclear {
            HistoryRepository.add(record, imageData: prepared.upload, fullImageData: fullData)
            WidgetCenter.shared.reloadAllTimelines()
        }

        let labels = results.map { result -> String in
            switch result {
            case .success(let value): value.verdict.title
            case .failure: "Failed"
            }
        }
        return CheckOutcome(
            record: record,
            detectorMs: detectorMs,
            samplesRequested: uploads.count,
            samplesUsed: successes.count,
            sampleResults: labels
        )
    }

    // MARK: Convenience

    /// One-call check used by the share extension and in-app picks; follows the Smart Crop setting.
    static func check(imageData: Data, source: CheckSource) async throws -> CheckRecord {
        HiveService.warmUp()
        let prepared = try await prepare(imageData, source: source, smartCrop: CheckSettings.smartCrop)
        return try await analyze(prepared, source: source).record
    }

    /// Sends an already-compressed JPEG as is. `save: false` keeps diagnostic runs out of History.
    static func analyze(jpeg: Data, source: CheckSource, save: Bool = true) async throws -> CheckRecord {
        let prepared = PreparedImage(upload: jpeg, report: nil, fullImage: nil, isScreenshot: false)
        return try await analyze(prepared, source: source, save: save).record
    }
}
