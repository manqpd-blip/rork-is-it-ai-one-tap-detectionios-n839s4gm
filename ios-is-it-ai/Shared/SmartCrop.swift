import CoreGraphics
import Foundation
import UIKit
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Public types

/// How the checked area of a screenshot was chosen.
nonisolated enum CropMethod: String, Codable, Sendable {
    case video
    case image
    case intelligence
    case fullScreen

    var tag: String {
        switch self {
        case .video: "Video frame"
        case .image: "Image"
        case .intelligence: "Picked by Apple Intelligence"
        case .fullScreen: "Full screen"
        }
    }

    var symbol: String {
        switch self {
        case .video: "film"
        case .image: "photo"
        case .intelligence: "sparkles"
        case .fullScreen: "iphone"
        }
    }
}

/// The checked area, stored normalised (0...1, top-left origin) so it maps onto any copy of the screenshot.
nonisolated struct CropInfo: Codable, Hashable, Sendable {
    var method: CropMethod
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    static let fullScreen = CropInfo(method: .fullScreen, rect: CGRect(x: 0, y: 0, width: 1, height: 1))

    init(method: CropMethod, rect: CGRect) {
        self.method = method
        x = Double(rect.minX)
        y = Double(rect.minY)
        width = Double(rect.width)
        height = Double(rect.height)
    }

    var isCropped: Bool { method != .fullScreen }
    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// What Smart Crop decided and why, for History and Diagnostics.
nonisolated struct SmartCropReport: Sendable {
    var info: CropInfo
    var candidates: Int = 0
    var torn: Bool = false
    var visionUsed: Bool = false
    var askedIntelligence: Bool = false
    var intelligenceAnswered: Bool = false
    var reason: String
    var ms: Int = 0
}

// MARK: - Smart Crop

/// Finds the photo or video frame someone is looking at in a screenshot.
/// Step 1 is a fast pixel pass plus on-device Vision (text and faces). Step 2, only when step 1 is torn
/// between options, asks Apple Intelligence (iOS 27) to pick between numbered boxes.
/// Anything uncertain falls back to the full screenshot.
nonisolated enum SmartCrop {
    /// Total time for the pixel pass + Vision.
    static let budget: Duration = .milliseconds(300)
    /// Extra time Apple Intelligence may take when the pixel pass is torn.
    static let intelligenceBudget: Duration = .milliseconds(750)

    private static let unit = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func analyze(_ image: CGImage, allowIntelligence: Bool = true) async -> SmartCropReport {
        let start = ContinuousClock.now
        func done(_ report: SmartCropReport) -> SmartCropReport {
            var finished = report
            finished.ms = elapsedMs(since: start)
            return finished
        }

        let picker = allowIntelligence ? IntelligenceSupport.makePicker() : nil

        guard let pixels = MediaFinder.analyze(image) else {
            return done(SmartCropReport(info: .fullScreen, reason: "Couldn't read pixels"))
        }
        if pixels.fillsScreen {
            return done(SmartCropReport(info: .fullScreen, reason: "Content fills the screen"))
        }
        var candidates = pixels.candidates.map { MediaFinder.scored($0) }.sorted { $0.score > $1.score }
        guard !candidates.isEmpty else {
            return done(SmartCropReport(info: .fullScreen, reason: "No photo or video found"))
        }

        var report = SmartCropReport(info: .fullScreen, reason: "")
        report.candidates = candidates.count

        // Vision: text coverage and faces inside the most likely areas.
        let remaining = budget - (ContinuousClock.now - start)
        if remaining > .milliseconds(70) {
            let focus = candidates.prefix(3).map(\.rect).reduce(CGRect.null) { $0.union($1) }
                .insetBy(dx: -0.02, dy: -0.02)
                .intersection(unit)
            if let findings = await VisionProbe.run(image, focus: focus, timeout: remaining - .milliseconds(15)) {
                report.visionUsed = true
                candidates = candidates
                    .map { MediaFinder.scored(MediaFinder.applying(findings, to: $0)) }
                    .sorted { $0.score > $1.score }
            }
        }

        let viable = candidates.filter { $0.fill >= 0.4 && $0.distinct >= 24 && $0.textCoverage <= 0.3 }
        guard let top = viable.first else {
            report.reason = "Not confident, used the full screen"
            return done(report)
        }
        if top.area > 0.8 {
            report.reason = "Content fills the screen"
            return done(report)
        }

        var chosen = top
        var method: CropMethod = top.isVideo ? .video : .image
        report.reason = top.isVideo ? "Video with bars" : "Clear winner"

        if viable.count > 1, viable[1].score > 0.75 * top.score {
            report.torn = true
            report.reason = "Torn, picked the biggest and most central"
            if let picker {
                report.askedIntelligence = true
                let options = Array(viable.prefix(4))
                if let answer = await picker.pick(image: image, boxes: options.map(\.rect), timeout: intelligenceBudget) {
                    report.intelligenceAnswered = true
                    if answer == 0 {
                        report.reason = "Apple Intelligence saw no main image"
                        return done(report)
                    }
                    if answer <= options.count {
                        chosen = options[answer - 1]
                        method = .intelligence
                        report.reason = "Apple Intelligence picked box \(answer) of \(options.count)"
                    }
                } else {
                    report.reason = "Apple Intelligence too slow, picked the biggest and most central"
                }
            }
        }

        let padded = chosen.rect.insetBy(dx: -0.015, dy: -0.008).intersection(unit)
        report.info = CropInfo(method: method, rect: padded)
        return done(report)
    }
}

// MARK: - Step 1: pixel pass

nonisolated struct CropCandidate: Sendable {
    var rect: CGRect
    var fill: Double
    var distinct: Int
    var isVideo: Bool
    var faceBoost: Double = 1
    var textCoverage: Double = 0
    var score: Double = 0

    var area: Double { Double(rect.width * rect.height) }
}

nonisolated struct PixelAnalysis: Sendable {
    let fillsScreen: Bool
    let candidates: [CropCandidate]
}

/// Looks for large rectangles of photo-like detail that stand apart from the app's background colour.
nonisolated enum MediaFinder {
    /// The analysis copy's short side, in pixels.
    static let shortSide = 240
    /// Grid cell size in analysis pixels.
    static let cell = 6

    static func analyze(_ image: CGImage) -> PixelAnalysis? {
        let iw = image.width, ih = image.height
        guard iw > 0, ih > 0 else { return nil }
        let scale = Double(shortSide) / Double(min(iw, ih))
        let w = max(cell * 4, Int((Double(iw) * scale).rounded()))
        let h = max(cell * 4, Int((Double(ih) * scale).rounded()))
        let n = w * h

        var rgba = [UInt8](repeating: 0, count: n * 4)
        let drew = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drew else { return nil }

        // Background = the most common colour (4 bits per channel).
        var keys = [UInt16](repeating: 0, count: n)
        var histogram = [Int](repeating: 0, count: 4096)
        for i in 0..<n {
            let key = (Int(rgba[i * 4]) >> 4) << 8 | (Int(rgba[i * 4 + 1]) >> 4) << 4 | (Int(rgba[i * 4 + 2]) >> 4)
            keys[i] = UInt16(key)
            histogram[key] += 1
        }
        var mode = 0
        for key in 1..<4096 where histogram[key] > histogram[mode] { mode = key }
        let backgroundShare = Double(histogram[mode]) / Double(n)
        var sumR = 0, sumG = 0, sumB = 0
        for i in 0..<n where Int(keys[i]) == mode {
            sumR += Int(rgba[i * 4]); sumG += Int(rgba[i * 4 + 1]); sumB += Int(rgba[i * 4 + 2])
        }
        let count = max(1, histogram[mode])
        let bgR = sumR / count, bgG = sumG / count, bgB = sumB / count
        let darkBackground = max(bgR, max(bgG, bgB)) < 24

        // Almost no single background colour: a full-screen photo, video or game.
        if backgroundShare < 0.2 {
            return PixelAnalysis(fillsScreen: true, candidates: [])
        }

        // Pixels that differ from the background, plus brightness for texture.
        var content = [UInt8](repeating: 0, count: n)
        var luma = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let r = Int(rgba[i * 4]), g = Int(rgba[i * 4 + 1]), b = Int(rgba[i * 4 + 2])
            let distance = max(abs(r - bgR), max(abs(g - bgG), abs(b - bgB)))
            content[i] = distance > 36 ? 1 : 0
            luma[i] = Float(r * 3 + g * 6 + b) / 10
        }

        // Media cells: almost entirely non-background and textured (not a flat button or bubble).
        let gw = w / cell, gh = h / cell
        let perCell = Float(cell * cell)
        var media = [Bool](repeating: false, count: gw * gh)
        for cy in 0..<gh {
            for cx in 0..<gw {
                var hits = 0
                var sum: Float = 0
                var sumSquares: Float = 0
                for y in (cy * cell)..<(cy * cell + cell) {
                    let row = y * w
                    for x in (cx * cell)..<(cx * cell + cell) {
                        let i = row + x
                        hits += Int(content[i])
                        let l = luma[i]
                        sum += l
                        sumSquares += l * l
                    }
                }
                let mean = sum / perCell
                let variance = max(0, sumSquares / perCell - mean * mean)
                media[cy * gw + cx] = Float(hits) / perCell >= 0.9 && variance >= 9
            }
        }

        // Close small holes (flat sky, dark corners) so each picture is one blob.
        let pad = 2
        let pw = gw + pad * 2, ph = gh + pad * 2
        var grid = [Bool](repeating: false, count: pw * ph)
        for cy in 0..<gh {
            for cx in 0..<gw where media[cy * gw + cx] {
                grid[(cy + pad) * pw + cx + pad] = true
            }
        }
        grid = morph(grid, width: pw, height: ph, dilate: true)
        grid = morph(grid, width: pw, height: ph, dilate: true)
        grid = morph(grid, width: pw, height: ph, dilate: false)
        grid = morph(grid, width: pw, height: ph, dilate: false)
        var closed = [Bool](repeating: false, count: gw * gh)
        for cy in 0..<gh {
            for cx in 0..<gw {
                closed[cy * gw + cx] = grid[(cy + pad) * pw + cx + pad]
            }
        }

        // Connected blobs → split on background gaps → candidates.
        var labels = [Int](repeating: 0, count: gw * gh)
        var nextLabel = 0
        var candidates: [CropCandidate] = []
        for start in 0..<(gw * gh) where closed[start] && labels[start] == 0 {
            nextLabel += 1
            var stack = [start]
            labels[start] = nextLabel
            var minX = gw, maxX = 0, minY = gh, maxY = 0
            while let index = stack.popLast() {
                let cx = index % gw, cy = index / gw
                minX = min(minX, cx); maxX = max(maxX, cx); minY = min(minY, cy); maxY = max(maxY, cy)
                for (nx, ny) in [(cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)]
                where nx >= 0 && ny >= 0 && nx < gw && ny < gh {
                    let neighbor = ny * gw + nx
                    if closed[neighbor] && labels[neighbor] == 0 {
                        labels[neighbor] = nextLabel
                        stack.append(neighbor)
                    }
                }
            }

            let px0 = minX * cell, px1 = min(w, (maxX + 1) * cell)
            let py0 = minY * cell, py1 = min(h, (maxY + 1) * cell)
            guard px1 > px0, py1 > py0 else { continue }

            var rowFraction = [Double](repeating: 0, count: py1 - py0)
            for y in py0..<py1 {
                var hits = 0
                let row = y * w
                for x in px0..<px1 { hits += Int(content[row + x]) }
                rowFraction[y - py0] = Double(hits) / Double(px1 - px0)
            }
            for (r0, r1) in bands(rowFraction, threshold: 0.12) {
                let top = py0 + r0, bottom = py0 + r1
                var columnFraction = [Double](repeating: 0, count: px1 - px0)
                for x in px0..<px1 {
                    var hits = 0
                    for y in top..<bottom { hits += Int(content[y * w + x]) }
                    columnFraction[x - px0] = Double(hits) / Double(bottom - top)
                }
                for (c0, c1) in bands(columnFraction, threshold: 0.12) {
                    let left = px0 + c0, right = px0 + c1
                    let rect = CGRect(
                        x: Double(left) / Double(w), y: Double(top) / Double(h),
                        width: Double(right - left) / Double(w), height: Double(bottom - top) / Double(h)
                    )
                    let area = Double(rect.width * rect.height)
                    guard area >= 0.05, rect.width >= 0.3, rect.height >= 0.06 else { continue }

                    // How much of the area is photo-like texture.
                    let cy0 = min(gh - 1, top / cell), cy1 = min(gh, max(cy0 + 1, bottom / cell))
                    let cx0 = min(gw - 1, left / cell), cx1 = min(gw, max(cx0 + 1, right / cell))
                    var mediaCells = 0
                    for cy in cy0..<cy1 {
                        for cx in cx0..<cx1 where media[cy * gw + cx] { mediaCells += 1 }
                    }
                    let fill = Double(mediaCells) / Double(max(1, (cy1 - cy0) * (cx1 - cx0)))

                    // Photos have many colours; interface has few.
                    var colors = [Int](repeating: 0, count: 4096)
                    for y in top..<bottom {
                        let row = y * w
                        for x in left..<right { colors[Int(keys[row + x])] += 1 }
                    }
                    let minimum = max(2, Int(Double((bottom - top) * (right - left)) * 0.0005))
                    let distinct = colors.reduce(0) { $0 + ($1 >= minimum ? 1 : 0) }

                    let isVideo = darkBackground && (rect.width > 0.9 || rect.height > 0.9)
                    candidates.append(CropCandidate(rect: rect, fill: fill, distinct: distinct, isVideo: isVideo))
                }
            }
        }
        return PixelAnalysis(fillsScreen: false, candidates: candidates)
    }

    /// Bigger, more central, more photo-like, with faces and without text wins.
    static func scored(_ candidate: CropCandidate) -> CropCandidate {
        var c = candidate
        let centrality = 1 - (abs(Double(c.rect.midY) - 0.5) + 0.5 * abs(Double(c.rect.midX) - 0.5))
        let cutOff = (c.rect.minY < 0.05 || c.rect.maxY > 0.96) && c.area < 0.5 ? 0.75 : 1
        let interface = c.distinct < 24 ? 0.4 : 1
        let text = c.textCoverage > 0.08 ? max(0.25, 1 - c.textCoverage * 3) : 1
        c.score = pow(c.area, 0.6) * centrality * (0.5 + 0.5 * c.fill) * cutOff * interface * c.faceBoost * text
        return c
    }

    /// Keeps faces fully inside the crop and penalises areas covered in text.
    static func applying(_ findings: VisionFindings, to candidate: CropCandidate) -> CropCandidate {
        var c = candidate
        for face in findings.faces {
            let overlap = face.intersection(c.rect)
            guard !overlap.isNull, face.width > 0, face.height > 0 else { continue }
            let inside = Double(overlap.width * overlap.height) / Double(face.width * face.height)
            if inside >= 0.6 { c.faceBoost = 1.25 }
            if inside > 0.2 && inside < 0.95 {
                let grown = c.rect.union(face.insetBy(dx: -face.width * 0.1, dy: -face.height * 0.1))
                    .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                if Double(grown.width * grown.height) <= c.area * 1.2 { c.rect = grown }
            }
        }
        var covered = 0.0
        for box in findings.text {
            let overlap = box.intersection(c.rect)
            guard !overlap.isNull else { continue }
            covered += Double(overlap.width * overlap.height)
        }
        c.textCoverage = c.area > 0 ? min(1, covered / c.area) : 0
        return c
    }

    private static func morph(_ grid: [Bool], width: Int, height: Int, dilate: Bool) -> [Bool] {
        var out = [Bool](repeating: false, count: grid.count)
        for y in 0..<height {
            for x in 0..<width {
                var any = false
                var all = true
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        let value = nx >= 0 && ny >= 0 && nx < width && ny < height && grid[ny * width + nx]
                        if value { any = true } else { all = false }
                    }
                }
                out[y * width + x] = dilate ? any : all
            }
        }
        return out
    }

    /// Runs of indices whose value is at least `threshold`, as half-open ranges.
    private static func bands(_ values: [Double], threshold: Double) -> [(Int, Int)] {
        var result: [(Int, Int)] = []
        var start: Int?
        for (i, value) in values.enumerated() {
            if value >= threshold, start == nil { start = i }
            if value < threshold, let s = start {
                result.append((s, i))
                start = nil
            }
        }
        if let s = start { result.append((s, values.count)) }
        return result
    }
}

// MARK: - Step 1b: Vision

nonisolated struct VisionFindings: Sendable {
    /// Normalised screen rects, top-left origin.
    var text: [CGRect]
    var faces: [CGRect]
}

/// Fast on-device text and face detection inside the most likely areas, within a deadline.
nonisolated enum VisionProbe {
    static func run(_ image: CGImage, focus: CGRect, timeout: Duration) async -> VisionFindings? {
        guard !focus.isNull, focus.width > 0, focus.height > 0 else { return nil }
        let pixelRect = CGRect(
            x: focus.minX * CGFloat(image.width), y: focus.minY * CGFloat(image.height),
            width: focus.width * CGFloat(image.width), height: focus.height * CGFloat(image.height)
        ).integral
        guard let region = image.cropping(to: pixelRect),
              let small = ImagePreparer.scaled(region, maxDimension: 900) else { return nil }

        let requests = VisionRequests()
        return await firstResult(timeout: timeout, onTimeout: { requests.cancel() }) {
            let handler = VNImageRequestHandler(cgImage: small, options: [:])
            do {
                try handler.perform([requests.text, requests.faces])
            } catch {
                return nil
            }
            // Vision rects are bottom-left based and relative to the region we passed in.
            func toScreen(_ box: CGRect) -> CGRect {
                CGRect(
                    x: focus.minX + box.minX * focus.width,
                    y: focus.minY + (1 - box.maxY) * focus.height,
                    width: box.width * focus.width,
                    height: box.height * focus.height
                )
            }
            let text = (requests.text.results ?? []).map { toScreen($0.boundingBox) }
            let faces = (requests.faces.results ?? []).map { toScreen($0.boundingBox) }
            return VisionFindings(text: text, faces: faces)
        }
    }
}

nonisolated private final class VisionRequests: @unchecked Sendable {
    let text: VNRecognizeTextRequest
    let faces: VNDetectFaceRectanglesRequest

    init() {
        text = VNRecognizeTextRequest()
        text.recognitionLevel = .fast
        text.usesLanguageCorrection = false
        faces = VNDetectFaceRectanglesRequest()
    }

    func cancel() {
        text.cancel()
        faces.cancel()
    }
}

// MARK: - Step 2: Apple Intelligence

/// Something that can pick one of several numbered boxes on a screenshot (0 = none).
nonisolated protocol CropPicking: Sendable {
    func pick(image: CGImage, boxes: [CGRect], timeout: Duration) async -> Int?
}

/// What Apple Intelligence can do for Smart Crop on this iPhone.
nonisolated enum IntelligenceStatus: Sendable {
    case ready
    case needsIOS27
    case notEnabled
    case notReady
    case notSupported

    var line: String {
        switch self {
        case .ready: "Apple Intelligence is on. It steps in when two images look equally likely."
        case .needsIOS27: "Apple Intelligence found. Picking images needs iOS 27, so on-device vision is used for now."
        case .notEnabled: "Using on-device vision. Turn on Apple Intelligence in Settings for smarter picks."
        case .notReady: "Using on-device vision while Apple Intelligence finishes downloading."
        case .notSupported: "Using on-device vision. Apple Intelligence isn't available on this iPhone."
        }
    }

    var isReady: Bool { self == .ready }
}

nonisolated enum IntelligenceSupport {
    /// Image understanding is only in the iOS 27 SDK and later.
    static var supportsImages: Bool {
#if canImport(FoundationModels) && canImport(SwiftUI, _version: 8.0)
        if #available(iOS 27.0, *) { return true }
#endif
        return false
    }

    static var status: IntelligenceStatus {
#if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return supportsImages ? .ready : .needsIOS27
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return .notSupported
                case .appleIntelligenceNotEnabled: return .notEnabled
                case .modelNotReady: return .notReady
                @unknown default: return .notSupported
                }
            }
        }
#endif
        return .needsIOS27
    }

    /// A ready, pre-warmed picker, or nil when Apple Intelligence can't look at images here.
    static func makePicker() -> (any CropPicking)? {
#if canImport(FoundationModels) && canImport(SwiftUI, _version: 8.0)
        if #available(iOS 27.0, *), status == .ready {
            return AppleIntelligenceCropPicker()
        }
#endif
        return nil
    }
}

#if canImport(FoundationModels) && canImport(SwiftUI, _version: 8.0)
@available(iOS 27.0, *)
nonisolated private final class AppleIntelligenceCropPicker: CropPicking, @unchecked Sendable {
    private let session: LanguageModelSession

    init() {
        session = LanguageModelSession(instructions: """
        You look at phone screenshots. Numbered red boxes mark possible photos or videos on the screen. \
        Reply with only the number of the box holding the photo or video the person is most likely looking at. \
        Reply 0 if no box holds the main photo or video.
        """)
        session.prewarm()
    }

    func pick(image: CGImage, boxes: [CGRect], timeout: Duration) async -> Int? {
        guard !boxes.isEmpty, let annotated = CropAnnotator.annotate(image, boxes: boxes) else { return nil }
        let session = self.session
        let count = boxes.count
        return await firstResult(timeout: timeout, onTimeout: {}) {
            do {
                let response = try await session.respond(options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 4)) {
                    "There are \(count) numbered boxes. Which one holds the main photo or video? Reply with one number from 0 to \(count)."
                    Attachment(annotated)
                }
                guard let digit = response.content.first(where: \.isNumber), let value = Int(String(digit)),
                      (0...count).contains(value) else { return nil }
                return value
            } catch {
                return nil
            }
        }
    }
}
#endif

/// Draws numbered boxes on a small copy of the screenshot for Apple Intelligence.
nonisolated enum CropAnnotator {
    static func annotate(_ image: CGImage, boxes: [CGRect]) -> CGImage? {
        let scale = min(1, 768 / Double(max(image.width, image.height)))
        let size = CGSize(width: (Double(image.width) * scale).rounded(), height: (Double(image.height) * scale).rounded())
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 26, weight: .black),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph
            ]
            for (index, box) in boxes.enumerated() {
                let rect = CGRect(x: box.minX * size.width, y: box.minY * size.height, width: box.width * size.width, height: box.height * size.height)
                UIColor.systemRed.setStroke()
                let outline = UIBezierPath(rect: rect.insetBy(dx: 2, dy: 2))
                outline.lineWidth = 4
                outline.stroke()
                let tag = CGRect(x: rect.minX + 6, y: rect.minY + 6, width: 38, height: 38)
                UIColor.systemRed.setFill()
                UIBezierPath(roundedRect: tag, cornerRadius: 8).fill()
                ("\(index + 1)" as NSString).draw(in: tag.insetBy(dx: 0, dy: 3), withAttributes: attributes)
            }
        }
        return rendered.cgImage
    }
}

// MARK: - Deadline helper

/// Runs `work` and returns its value, or nil if `timeout` passes first. Never waits for the loser.
nonisolated func firstResult<T: Sendable>(
    timeout: Duration,
    onTimeout: @escaping @Sendable () -> Void,
    _ work: @escaping @Sendable () async -> T?
) async -> T? {
    await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
        let gate = OnceGate()
        let worker = Task.detached(priority: .userInitiated) {
            let value = await work()
            if gate.claim() { continuation.resume(returning: value) }
        }
        Task.detached {
            try? await Task.sleep(for: timeout)
            if gate.claim() {
                onTimeout()
                worker.cancel()
                continuation.resume(returning: nil)
            }
        }
    }
}

nonisolated private final class OnceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !claimed else { return false }
        claimed = true
        return true
    }
}
