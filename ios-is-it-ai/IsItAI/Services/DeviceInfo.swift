import Foundation

/// Hardware facts the setup flow depends on.
nonisolated enum DeviceInfo {
    /// e.g. "iPhone16,1". On the simulator, the simulated model.
    static var modelIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated
        }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// iPhone 15 Pro / Pro Max (16,1 / 16,2) and every iPhone from the 16 family on have an Action Button.
    static var hasActionButton: Bool {
        let id = modelIdentifier
        guard id.hasPrefix("iPhone") else { return false }
        let numbers = id.dropFirst("iPhone".count).split(separator: ",").compactMap { Int($0) }
        guard let major = numbers.first else { return false }
        if major >= 17 { return true }
        if major == 16, let minor = numbers.dropFirst().first { return minor == 1 || minor == 2 }
        return false
    }
}
