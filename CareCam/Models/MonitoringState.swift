import SwiftUI

/// High-level state of the monitoring session.
///
/// In Phase 1 this is driven manually by the Start/Stop button. In later phases
/// it is driven by the camera + pose-detection pipeline and the out-of-bed /
/// return-to-bed confirmation windows.
enum MonitoringState: String, Codable, CaseIterable {
    /// Not monitoring.
    case idle
    /// Monitoring; a person is detected inside the bed zone.
    case inBed
    /// Monitoring; a person is detected outside the bed zone (within the alert threshold).
    case outOfBed
    /// Monitoring; person has been out of bed beyond the threshold and an alert was sent.
    case alerted
    /// Monitoring; no person currently detected in frame.
    case noPersonDetected

    var isMonitoring: Bool { self != .idle }

    var displayName: String {
        switch self {
        case .idle: return "Idle"
        case .inBed: return "In Bed"
        case .outOfBed: return "Out of Bed"
        case .alerted: return "Alert Sent"
        case .noPersonDetected: return "No Person Detected"
        }
    }

    var systemImage: String {
        switch self {
        case .idle: return "moon.zzz"
        case .inBed: return "bed.double"
        case .outOfBed: return "figure.walk"
        case .alerted: return "exclamationmark.triangle.fill"
        case .noPersonDetected: return "questionmark.circle"
        }
    }

    var tintColor: Color {
        switch self {
        case .idle: return .secondary
        case .inBed: return .green
        case .outOfBed: return .orange
        case .alerted: return .red
        case .noPersonDetected: return .gray
        }
    }
}
