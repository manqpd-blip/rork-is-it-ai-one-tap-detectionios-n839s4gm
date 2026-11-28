import Foundation

/// Raw scores from Hive turned into a verdict.
nonisolated struct HiveResult: Sendable {
    let verdict: Verdict
    let confidence: Double
    let aiScore: Double
    let deepfakeScore: Double
    let likelyTool: String?
    /// Every class Hive returned, used to average Max Accuracy samples.
    var scores: [String: Double] = [:]
}

/// User-facing errors from a check.
nonisolated enum CheckError: LocalizedError, Sendable {
    case unreadableImage
    case offline
    case consentNeeded
    case rejected(String)
    case server(Int)
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .unreadableImage: "Couldn't read that image."
        case .offline: "No connection. Try again in a moment."
        case .consentNeeded: "Approval needed. Open Is it AI? once to allow checking."
        case .rejected(let message): message
        case .server(let code): "Detection service error (\(code)). Try again."
        case .unexpectedResponse: "Got an unexpected answer. Try again."
        }
    }
}

/// Talks to Hive's AI-generated and deepfake content detection model.
nonisolated struct HiveService: Sendable {
    // TODO: Move this key to a server before publishing so it can't be extracted from the app.
    private static let apiKey = "k7HiB65dwNdklnQenfb11w=="
    // Deploy (formerly Hive) still serves this model from api.thehive.ai — api.deploy.com does not
    // host it (404). Recheck docs.deploy.com before moving anything.
    private static let endpoint = URL(string: "https://api.thehive.ai/api/v3/hive/ai-generated-and-deepfake-content-detection")!

    private static let nonGeneratorClasses: Set<String> = [
        "not_ai_generated", "ai_generated", "none", "inconclusive", "inconclusive_video",
        "deepfake", "not_ai_generated_audio", "ai_generated_audio"
    ]

    private static let toolNames: [String: String] = [
        "midjourney": "Midjourney", "dalle": "DALL·E", "flux": "Flux", "flux2": "Flux 2", "flux3": "Flux 3",
        "stablediffusion": "Stable Diffusion", "stablediffusionxl": "Stable Diffusion XL",
        "stablediffusioninpaint": "Stable Diffusion Inpaint", "sdxlinpaint": "SDXL Inpaint",
        "sora": "Sora", "sora2": "Sora 2", "4o": "GPT-4o", "gptimage1_5": "GPT Image 1.5", "gptimage2": "GPT Image 2",
        "gemini": "Gemini", "gemini3": "Gemini 3 (Nano Banana)", "grok": "Grok", "grokimagine": "Grok Imagine",
        "imagen": "Imagen", "imagen4": "Imagen 4", "veo3": "Veo 3", "kling": "Kling", "runway": "Runway",
        "adobefirefly": "Adobe Firefly", "ideogram": "Ideogram", "leonardo": "Leonardo",
        "bingimagecreator": "Bing Image Creator", "seedream": "Seedream", "seedance": "Seedance",
        "seedance2": "Seedance 2", "heygen": "HeyGen", "hailuo": "Hailuo", "luma": "Luma", "pika": "Pika",
        "recraft": "Recraft", "krea": "Krea", "higgsfield": "Higgsfield", "qwen": "Qwen", "wan": "Wan",
        "hunyuan": "Hunyuan", "reve": "Reve", "meta": "Meta AI", "minimax": "MiniMax", "pixverse": "PixVerse",
        "kandinsky": "Kandinsky", "gan": "GAN face generator", "liveportrait": "LivePortrait",
        "hedra": "Hedra", "sadtalker": "SadTalker", "ltx": "LTX Video", "hidream": "HiDream",
        "imagineart": "ImagineArt", "other_image_generators": "Another AI generator"
    ]

    /// One shared session so the TLS connection opened by `warmUp()` is reused for the upload.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// Opens the connection to Hive while the image is still being prepared.
    static func warmUp() {
        var request = URLRequest(url: URL(string: "https://api.thehive.ai/")!, timeoutInterval: 5)
        request.httpMethod = "HEAD"
        session.dataTask(with: request).resume()
    }

    private static let retryableErrors: Set<URLError.Code> = [
        .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .secureConnectionFailed
    ]

    /// Sends a JPEG to Deploy (formerly Hive) and returns the verdict. Retries once, quickly, on a dropped connection.
    func analyze(jpeg: Data) async throws -> HiveResult {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("Bearer \(Self.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = RequestBody(input: [.init(media_base64: jpeg.base64EncodedString())])
        request.httpBody = try JSONEncoder().encode(body)

        var data = Data()
        var response: URLResponse?
        for attempt in 0..<2 {
            do {
                (data, response) = try await Self.session.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                if attempt == 0, [502, 503, 504].contains(code) {
                    try? await Task.sleep(for: .milliseconds(200))
                    continue
                }
                break
            } catch let error as URLError where attempt == 0 && Self.retryableErrors.contains(error.code) {
                try? await Task.sleep(for: .milliseconds(200))
                continue
            } catch {
                throw CheckError.offline
            }
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let decoded = try? JSONDecoder().decode(ResponseBody.self, from: data)
        guard (200..<300).contains(status) else {
            if let message = decoded?.message {
                if message.contains("paused") {
                    throw CheckError.rejected("The detection service is paused. Try again shortly.")
                }
                if status == 400 {
                    throw CheckError.rejected(message.contains("processing your file") ? "Hive couldn't read that image. Try another one." : message)
                }
            }
            throw CheckError.server(status)
        }
        guard let outputs = decoded?.output, !outputs.isEmpty else {
            throw CheckError.unexpectedResponse
        }
        var scores: [String: Double] = [:]
        for output in outputs {
            for item in output.classes {
                scores[item.name] = max(scores[item.name] ?? 0, item.value)
            }
        }
        return Self.interpret(scores: scores)
    }

    /// Averages every class across samples (a class missing from one sample counts as 0) and re-applies the rule.
    static func average(_ results: [HiveResult]) -> HiveResult? {
        guard let first = results.first else { return nil }
        guard results.count > 1 else { return first }
        let keys = Set(results.flatMap { $0.scores.keys })
        var averaged: [String: Double] = [:]
        for key in keys {
            averaged[key] = results.reduce(0) { $0 + ($1.scores[key] ?? 0) } / Double(results.count)
        }
        if averaged["ai_generated"] == nil {
            averaged["ai_generated"] = results.reduce(0) { $0 + $1.aiScore } / Double(results.count)
        }
        if averaged["deepfake"] == nil {
            averaged["deepfake"] = results.reduce(0) { $0 + $1.deepfakeScore } / Double(results.count)
        }
        return interpret(scores: averaged)
    }

    /// Above this fake score the verdict is AI / Deepfake.
    static let fakeThreshold: Double = 0.10
    /// Below this fake score the verdict is Real. In between (inclusive) is Unclear.
    static let realThreshold: Double = 0.07

    /// Strict verdict rule: score = max(ai, deepfake); >10% fake, <7% real, 7–10% unclear.
    static func verdict(ai: Double, deepfake: Double) -> Verdict {
        let score = max(ai, deepfake)
        if score > fakeThreshold {
            return deepfake > ai ? .deepfake : .ai
        }
        if score < realThreshold {
            return .real
        }
        return .unclear
    }

    static func interpret(scores: [String: Double]) -> HiveResult {
        let ai = scores["ai_generated"] ?? 0
        let deepfake = scores["deepfake"] ?? 0

        let verdict = verdict(ai: ai, deepfake: deepfake)
        let confidence: Double = verdict == .unclear ? 0.5 : 1

        var tool: String?
        if verdict == .ai {
            let top = scores
                .filter { !nonGeneratorClasses.contains($0.key) }
                .max { $0.value < $1.value }
            if let top, top.value >= 0.15 {
                tool = toolNames[top.key] ?? top.key.capitalized
            }
        }
        return HiveResult(verdict: verdict, confidence: confidence, aiScore: ai, deepfakeScore: deepfake, likelyTool: tool, scores: scores)
    }
}

nonisolated private struct RequestBody: Encodable {
    struct Input: Encodable {
        let media_base64: String
    }
    let input: [Input]
}

nonisolated private struct ResponseBody: Decodable {
    struct Score: Decodable {
        let name: String
        let value: Double
        enum CodingKeys: String, CodingKey {
            case name = "class"
            case value
        }
    }
    struct Output: Decodable {
        let classes: [Score]
    }
    let output: [Output]?
    let message: String?
}
