import Foundation

/// Combines the per-frame detector outputs into the single `RawObservation` the
/// `MonitoringEngine` consumes.
///
/// Priority (highest-confidence signal wins):
/// 1. Body-pose point — a clearly visible person, used by location.
/// 2. Human rectangle — coarser presence (handles sitting / partial cover).
/// 3. Nothing — return `.noDetection` so the engine holds the last state.
///    A person who vanishes (e.g. under a blanket) is therefore treated as still
///    in bed, not as an exit, which is what prevents false alerts.
enum ObservationFuser {
    static func observation(
        bodyPoint: CGPoint?,
        humanRects: [CGRect],
        zone: NormalizedRect,
        overlapFraction: CGFloat = 0.3
    ) -> RawObservation {
        if let bodyPoint {
            return zone.contains(x: bodyPoint.x, y: bodyPoint.y) ? .inZone : .outOfZone
        }

        if !humanRects.isEmpty {
            let anyInZone = humanRects.contains { overlaps($0, zone: zone, minFraction: overlapFraction) }
            return anyInZone ? .inZone : .outOfZone
        }

        return .noDetection
    }

    /// True if a meaningful fraction of the human box lies within the bed zone.
    static func overlaps(_ rect: CGRect, zone: NormalizedRect, minFraction: CGFloat) -> Bool {
        let zoneRect = CGRect(x: zone.x, y: zone.y, width: zone.width, height: zone.height)
        let intersection = zoneRect.intersection(rect)
        guard !intersection.isNull, intersection.width > 0, intersection.height > 0 else { return false }
        let intersectionArea = intersection.width * intersection.height
        let rectArea = max(rect.width * rect.height, 1e-6)
        return intersectionArea / rectArea >= minFraction
    }
}
