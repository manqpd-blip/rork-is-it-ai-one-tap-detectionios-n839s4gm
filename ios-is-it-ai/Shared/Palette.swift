import SwiftUI

/// The "alarm system for the internet" palette shared by the app, widget and share extension.
nonisolated enum Palette {
    static let canvas = Color(red: 0, green: 0, blue: 0)
    static let surface = Color(red: 20 / 255, green: 20 / 255, blue: 20 / 255)
    static let surfaceRaised = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
    static let text = Color(red: 245 / 255, green: 245 / 255, blue: 245 / 255)
    static let textSecondary = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)
    static let signal = Color(red: 50 / 255, green: 215 / 255, blue: 75 / 255)
    static let alarm = Color(red: 1, green: 59 / 255, blue: 48 / 255)
    static let caution = Color(red: 1, green: 159 / 255, blue: 10 / 255)
    static let hairline = Color.white.opacity(0.08)
}
