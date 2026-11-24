import Combine
import Foundation

final class AmbientSettings: ObservableObject {
    @Published var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Keys.enabled) }
    }

    @Published var maxDelta: Double {
        didSet { defaults.set(maxDelta, forKey: Keys.maxDelta) }
    }

    @Published var sampleInterval: Double {
        didSet { defaults.set(sampleInterval, forKey: Keys.sampleInterval) }
    }

    /// Leave empty to automatically target your external display via BetterDisplay `-external`,
    /// or enter any substring of your monitor's name (e.g. "LG UltraFine", "Dell U2723QE").
    @Published var displayName: String {
        didSet { defaults.set(displayName, forKey: Keys.displayName) }
    }

    @Published var applyColorTemperature: Bool {
        didSet { defaults.set(applyColorTemperature, forKey: Keys.applyColorTemperature) }
    }

    @Published var allowHDRInBrightLight: Bool {
        didSet { defaults.set(allowHDRInBrightLight, forKey: Keys.allowHDRInBrightLight) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = defaults.object(forKey: Keys.enabled) as? Bool ?? false
        maxDelta = defaults.object(forKey: Keys.maxDelta) as? Double ?? 16
        sampleInterval = defaults.object(forKey: Keys.sampleInterval) as? Double ?? 8
        displayName = defaults.string(forKey: Keys.displayName) ?? ""
        applyColorTemperature = defaults.object(forKey: Keys.applyColorTemperature) as? Bool ?? false
        allowHDRInBrightLight = defaults.object(forKey: Keys.allowHDRInBrightLight) as? Bool ?? false
    }
}

private enum Keys {
    static let enabled = "enabled"
    static let maxDelta = "maxDelta"
    static let sampleInterval = "sampleInterval"
    static let displayName = "displayName"
    static let applyColorTemperature = "applyColorTemperature"
    static let allowHDRInBrightLight = "allowHDRInBrightLight"
}
