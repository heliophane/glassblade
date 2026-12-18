import Foundation
import Observation
import SwiftUI

enum SettingsTab: Hashable {
    case appearance
    case encryption
}

enum BubbleColor: String, CaseIterable, Identifiable, Sendable {
    case green
    case blue
    case accent
    case indigo
    case purple
    case pink
    case orange
    case teal
    case graphite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .green: "Green"
        case .blue: "Blue"
        case .accent: "System Accent"
        case .indigo: "Indigo"
        case .purple: "Purple"
        case .pink: "Pink"
        case .orange: "Orange"
        case .teal: "Teal"
        case .graphite: "Graphite"
        }
    }

    func fill(
        for colorScheme: ColorScheme = .light,
        contrast: ColorSchemeContrast = .standard
    ) -> Color {
        let increased = contrast == .increased
        switch self {
        case .green:
            return increased
                ? Color(red: 0x1B / 255, green: 0x7D / 255, blue: 0x48 / 255)
                : Color(red: 0x24 / 255, green: 0x9E / 255, blue: 0x5C / 255)
        case .blue:
            return increased
                ? Color(red: 0x08 / 255, green: 0x5E / 255, blue: 0xC0 / 255)
                : Color(red: 0x0B / 255, green: 0x74 / 255, blue: 0xE5 / 255)
        case .accent:
            return Color.accentColor
        case .indigo:
            return increased
                ? Color(red: 0x43 / 255, green: 0x40 / 255, blue: 0xB8 / 255)
                : Color(red: 0x58 / 255, green: 0x56 / 255, blue: 0xD6 / 255)
        case .purple:
            return increased
                ? Color(red: 0x73 / 255, green: 0x30 / 255, blue: 0x91 / 255)
                : Color(red: 0x8E / 255, green: 0x44 / 255, blue: 0xAD / 255)
        case .pink:
            return increased
                ? Color(red: 0xA8 / 255, green: 0x22 / 255, blue: 0x56 / 255)
                : Color(red: 0xC9 / 255, green: 0x32 / 255, blue: 0x6B / 255)
        case .orange:
            return increased
                ? Color(red: 0xA3 / 255, green: 0x44 / 255, blue: 0x04 / 255)
                : Color(red: 0xC4 / 255, green: 0x55 / 255, blue: 0x08 / 255)
        case .teal:
            return increased
                ? Color(red: 0x0E / 255, green: 0x66 / 255, blue: 0x6E / 255)
                : Color(red: 0x16 / 255, green: 0x7F / 255, blue: 0x88 / 255)
        case .graphite:
            return increased
                ? Color(red: 0x3F / 255, green: 0x44 / 255, blue: 0x4D / 255)
                : Color(red: 0x55 / 255, green: 0x5B / 255, blue: 0x65 / 255)
        }
    }
}

private struct OutgoingBubbleColorKey: EnvironmentKey {
    static let defaultValue: BubbleColor = .green
}

extension EnvironmentValues {
    var outgoingBubbleColor: BubbleColor {
        get { self[OutgoingBubbleColorKey.self] }
        set { self[OutgoingBubbleColorKey.self] = newValue }
    }
}

@MainActor @Observable
final class AppPreferences {
    static let outgoingBubbleColorKey = "outgoingBubbleColor"

    @ObservationIgnored private let defaults: UserDefaults

    var outgoingBubbleColor: BubbleColor {
        didSet {
            defaults.set(outgoingBubbleColor.rawValue, forKey: Self.outgoingBubbleColorKey)
        }
    }

    var selectedSettingsTab: SettingsTab = .appearance

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.string(forKey: Self.outgoingBubbleColorKey),
            let stored = BubbleColor(rawValue: raw)
        {
            outgoingBubbleColor = stored
        } else {
            outgoingBubbleColor = .green
        }
    }

    func resetAppearance() {
        outgoingBubbleColor = .green
    }
}
