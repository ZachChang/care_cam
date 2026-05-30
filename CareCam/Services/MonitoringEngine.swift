import Foundation

/// What a single processed frame tells us about the monitored person.
enum RawObservation {
    case inZone        // body detected inside the bed zone
    case outOfZone     // body detected outside the bed zone
    case noDetection   // no confident body detected this frame
}

/// Timing parameters for the monitoring state machine, sourced from settings.
struct MonitoringConfig {
    var outOfBedConfirm: TimeInterval
    var returnToBedConfirm: TimeInterval
    var alertThreshold: TimeInterval
    var reAlertCooldown: TimeInterval

    static func fromSettings(_ defaults: UserDefaults = .standard) -> MonitoringConfig {
        func intValue(_ key: String, fallback: Int) -> Int {
            let stored = defaults.integer(forKey: key)
            return stored > 0 ? stored : fallback
        }
        return MonitoringConfig(
            outOfBedConfirm: TimeInterval(intValue(SettingsKey.outOfBedConfirmSeconds, fallback: SettingsDefault.outOfBedConfirmSeconds)),
            returnToBedConfirm: TimeInterval(intValue(SettingsKey.returnToBedConfirmSeconds, fallback: SettingsDefault.returnToBedConfirmSeconds)),
            alertThreshold: TimeInterval(intValue(SettingsKey.alertThresholdMinutes, fallback: SettingsDefault.alertThresholdMinutes) * 60),
            reAlertCooldown: 5 * 60
        )
    }
}

/// Side effects the caller should act on after a step.
enum MonitoringEffect {
    case exitStarted(at: Date)
    case returnedToBed(at: Date)
    case alert(outFor: TimeInterval, since: Date)
}

/// Turns noisy per-frame observations into a confirmed occupancy decision and an
/// alert lifecycle.
///
/// Core rules that make this robust in the real world:
/// - A transition requires a *sustained* contrary observation for the relevant
///   confirmation window, tolerating brief detection dropouts within `graceGap`.
/// - `noDetection` never triggers a transition — it holds the last confirmed
///   state. A person who disappears under a blanket is therefore treated as still
///   in bed, not as an exit, which prevents false alerts.
final class MonitoringEngine {
    enum Occupancy { case unknown, inBed, outOfBed }

    private(set) var occupancy: Occupancy = .unknown
    private(set) var exitStartedAt: Date?
    private(set) var lastAlertAt: Date?

    private var pendingOutSince: Date?
    private var lastOutSeenAt: Date?
    private var pendingInSince: Date?
    private var lastInSeenAt: Date?

    /// Brief dropouts shorter than this don't break a confirmation streak.
    private let graceGap: TimeInterval = 2.0
    var config: MonitoringConfig

    init(config: MonitoringConfig) {
        self.config = config
    }

    /// Feed a new observation, then re-evaluate.
    func observe(_ raw: RawObservation, now: Date) -> [MonitoringEffect] {
        switch raw {
        case .inZone:
            if !(pendingInSince != nil && isContinuous(lastInSeenAt, now)) {
                pendingInSince = now
            }
            lastInSeenAt = now
            pendingOutSince = nil
            lastOutSeenAt = nil
        case .outOfZone:
            if !(pendingOutSince != nil && isContinuous(lastOutSeenAt, now)) {
                pendingOutSince = now
            }
            lastOutSeenAt = now
            pendingInSince = nil
            lastInSeenAt = nil
        case .noDetection:
            break // hold — no vote
        }
        return evaluate(now: now)
    }

    /// Re-evaluate based only on elapsed time (no new observation). Used by the
    /// periodic ticker so confirmation windows and the alert threshold still fire
    /// when the frame stream is momentarily idle.
    func evaluate(now: Date) -> [MonitoringEffect] {
        var effects: [MonitoringEffect] = []

        if let since = pendingOutSince,
           now.timeIntervalSince(since) >= config.outOfBedConfirm,
           occupancy != .outOfBed {
            occupancy = .outOfBed
            exitStartedAt = since
            lastAlertAt = nil
            pendingOutSince = nil
            effects.append(.exitStarted(at: since))
        }

        if let since = pendingInSince,
           now.timeIntervalSince(since) >= config.returnToBedConfirm,
           occupancy != .inBed {
            let wasOut = occupancy == .outOfBed
            occupancy = .inBed
            exitStartedAt = nil
            pendingInSince = nil
            if wasOut { effects.append(.returnedToBed(at: now)) }
        }

        if occupancy == .outOfBed, let start = exitStartedAt {
            let outFor = now.timeIntervalSince(start)
            if outFor >= config.alertThreshold, isAlertDue(now: now) {
                lastAlertAt = now
                effects.append(.alert(outFor: outFor, since: start))
            }
        }

        return effects
    }

    var displayState: MonitoringState {
        switch occupancy {
        case .unknown:
            if pendingOutSince != nil { return .outOfBed }
            if pendingInSince != nil { return .inBed }
            return .noPersonDetected
        case .inBed:
            return .inBed
        case .outOfBed:
            return lastAlertAt == nil ? .outOfBed : .alerted
        }
    }

    func outOfBedDuration(at now: Date) -> TimeInterval {
        guard occupancy == .outOfBed, let start = exitStartedAt else { return 0 }
        return now.timeIntervalSince(start)
    }

    private func isContinuous(_ lastSeen: Date?, _ now: Date) -> Bool {
        guard let lastSeen else { return false }
        return now.timeIntervalSince(lastSeen) <= graceGap
    }

    private func isAlertDue(now: Date) -> Bool {
        guard let last = lastAlertAt else { return true }
        return now.timeIntervalSince(last) >= config.reAlertCooldown
    }
}
