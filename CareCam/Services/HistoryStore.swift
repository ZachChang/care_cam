import Foundation
import Combine

/// Persists bed-exit history as JSON in `UserDefaults`, newest first.
///
/// Privacy: only timestamps and an alert flag are stored — never any image data.
@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var events: [BedExitEvent] = []

    private let key = SettingsKey.bedExitHistory
    private let maxEvents = 200

    init() {
        load()
    }

    func add(_ event: BedExitEvent) {
        events.insert(event, at: 0)
        if events.count > maxEvents {
            events.removeLast(events.count - maxEvents)
        }
        save()
    }

    func setReturn(id: UUID, at date: Date) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        events[index].returnTime = date
        save()
    }

    func markAlerted(id: UUID) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        events[index].alertSent = true
        save()
    }

    func clear() {
        events = []
        save()
    }

    private func load() {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let decoded = try? JSONDecoder().decode([BedExitEvent].self, from: data)
        else { return }
        events = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(events) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
