import Foundation

/// Centralized `UserDefaults` keys for everything persisted via `@AppStorage`.
///
/// Keeping the keys in one place avoids stringly-typed drift between the views
/// that read and write the same setting.
enum SettingsKey {
    static let alertThresholdMinutes = "settings.alertThresholdMinutes"
    static let outOfBedConfirmSeconds = "settings.outOfBedConfirmSeconds"
    static let returnToBedConfirmSeconds = "settings.returnToBedConfirmSeconds"
    static let telegramBotToken = "settings.telegramBotToken"
    static let telegramChatID = "settings.telegramChatID"
    /// When enabled, the Monitor screen hides the raw camera image and shows only
    /// the detected pose skeleton (privacy / "skeleton-only" view).
    static let privacyModeEnabled = "settings.privacyModeEnabled"
    /// When enabled, dark frames are brightened before pose detection (nighttime).
    static let lowLightBoost = "settings.lowLightBoost"
    /// The bed zone is stored as JSON-encoded `NormalizedRect`.
    static let bedZoneJSON = "settings.bedZoneJSON"
    /// Bed-exit history stored as JSON-encoded `[BedExitEvent]`.
    static let bedExitHistory = "history.bedExitEvents"
}

/// Default values for settings, used both as `@AppStorage` defaults and for reset actions.
enum SettingsDefault {
    static let alertThresholdMinutes = 5
    static let outOfBedConfirmSeconds = 10
    static let returnToBedConfirmSeconds = 10
    static let privacyModeEnabled = false
    static let lowLightBoost = true
}

/// Helpers for persisting the bed zone, which is not a primitive `@AppStorage` type.
enum BedZoneStore {
    static func load() -> NormalizedRect {
        guard
            let json = UserDefaults.standard.string(forKey: SettingsKey.bedZoneJSON),
            let data = json.data(using: .utf8),
            let rect = try? JSONDecoder().decode(NormalizedRect.self, from: data)
        else {
            return .default
        }
        return rect
    }

    static func save(_ rect: NormalizedRect) {
        guard
            let data = try? JSONEncoder().encode(rect.clamped()),
            let json = String(data: data, encoding: .utf8)
        else { return }
        UserDefaults.standard.set(json, forKey: SettingsKey.bedZoneJSON)
    }

    static func reset() {
        save(.default)
    }
}
