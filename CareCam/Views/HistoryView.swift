import SwiftUI

/// Bed-exit history, populated by the monitoring engine via `HistoryStore`.
struct HistoryView: View {
    @EnvironmentObject private var history: HistoryStore

    var body: some View {
        NavigationStack {
            Group {
                if history.events.isEmpty {
                    emptyState
                } else {
                    content
                }
            }
            .navigationTitle("History")
            .toolbar {
                if !history.events.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Clear", role: .destructive) {
                            history.clear()
                        }
                    }
                }
            }
        }
    }

    private var content: some View {
        List {
            Section {
                summaryRow
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            Section("Bed Exits") {
                ForEach(history.events) { event in
                    eventRow(event)
                }
            }
        }
    }

    private var summaryRow: some View {
        HStack(spacing: 12) {
            summaryCard(title: "Exits Today", value: "\(exitsToday)", systemImage: "figure.walk")
            summaryCard(title: "Alerts Today", value: "\(alertsToday)", systemImage: "bell.badge")
        }
    }

    private func summaryCard(title: String, value: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func eventRow(_ event: BedExitEvent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(event.exitTime.formatted(date: .abbreviated, time: .shortened))
                    .font(.headline)
                Spacer()
                if event.alertSent {
                    Image(systemName: "bell.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            Text(durationText(for: event))
                .font(.subheadline)
                .foregroundStyle(event.isOngoing ? .orange : .secondary)
        }
        .padding(.vertical, 2)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "clock.badge.questionmark")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("No bed-exit events yet")
                .font(.headline)
            Text("Once monitoring detects a confirmed bed exit, it will appear here with the time and duration.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private var exitsToday: Int {
        history.events.filter { Calendar.current.isDateInToday($0.exitTime) }.count
    }

    private var alertsToday: Int {
        history.events.filter { $0.alertSent && Calendar.current.isDateInToday($0.exitTime) }.count
    }

    private func durationText(for event: BedExitEvent) -> String {
        guard let duration = event.duration else { return "Ongoing" }
        let total = Int(duration)
        let minutes = total / 60
        let seconds = total % 60
        if minutes > 0 {
            return "Out of bed for \(minutes)m \(seconds)s"
        }
        return "Out of bed for \(seconds)s"
    }
}

#Preview {
    HistoryView()
        .environmentObject(HistoryStore())
}
