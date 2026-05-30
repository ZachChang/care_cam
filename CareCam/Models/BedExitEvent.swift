import Foundation

/// A single bed-exit episode: the monitored person left the bed zone, optionally
/// returned, and an alert may or may not have been sent during the episode.
///
/// Phase 1 only defines the model. Recording and persistence of real events is
/// implemented in a later phase once pose detection drives the state machine.
struct BedExitEvent: Identifiable, Codable, Equatable {
    let id: UUID
    /// When the person was confirmed out of the bed zone.
    let exitTime: Date
    /// When the person was confirmed back in the bed zone, if they have returned.
    var returnTime: Date?
    /// Whether a Telegram alert was sent for this episode.
    var alertSent: Bool

    init(id: UUID = UUID(), exitTime: Date, returnTime: Date? = nil, alertSent: Bool = false) {
        self.id = id
        self.exitTime = exitTime
        self.returnTime = returnTime
        self.alertSent = alertSent
    }

    /// True while the person has not yet returned to bed.
    var isOngoing: Bool { returnTime == nil }

    /// Duration out of bed, or nil if still ongoing.
    var duration: TimeInterval? {
        guard let returnTime else { return nil }
        return returnTime.timeIntervalSince(exitTime)
    }
}
