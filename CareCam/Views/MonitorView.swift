import SwiftUI
import Combine
import UIKit

/// Drives monitoring in Phase 3a: it feeds each detected pose into the
/// `MonitoringEngine`, which debounces raw observations into a confirmed state,
/// records bed-exit events, and decides when to send a Telegram alert.
@MainActor
final class MonitorViewModel: ObservableObject {
    @Published private(set) var state: MonitoringState = .idle
    @Published private(set) var outOfBedSeconds: TimeInterval = 0
    @Published private(set) var lastAlert: Date?

    private weak var camera: CameraSessionController?
    private var history: HistoryStore?
    private var cancellable: AnyCancellable?
    private var ticker: AnyCancellable?
    private let telegram = TelegramAlertService()

    private var zone: NormalizedRect = BedZoneStore.load()
    private var engine: MonitoringEngine?
    private var currentEventID: UUID?

    var isMonitoring: Bool { state.isMonitoring }

    func attach(camera: CameraSessionController, history: HistoryStore) {
        self.history = history
        guard self.camera == nil else { return }
        self.camera = camera
        cancellable = camera.$latestAnalysis
            .receive(on: RunLoop.main)
            .sink { [weak self] analysis in self?.handle(analysis: analysis) }
    }

    func toggleMonitoring() {
        isMonitoring ? stop() : start()
    }

    func start() {
        guard let camera else { return }
        zone = BedZoneStore.load()
        engine = MonitoringEngine(config: .fromSettings())
        currentEventID = nil
        camera.requestAccess { [weak self] granted in
            guard let self, granted else { return }
            self.state = self.engine?.displayState ?? .noPersonDetected
            self.outOfBedSeconds = 0
            UIApplication.shared.isIdleTimerDisabled = true
            camera.startMonitoring()
            self.startTicker()
        }
    }

    func stop() {
        camera?.stopMonitoring()
        stopTicker()
        engine = nil
        currentEventID = nil
        state = .idle
        outOfBedSeconds = 0
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func handle(analysis: FrameAnalysis?) {
        guard isMonitoring, let engine else { return }
        let now = Date()
        let raw = ObservationFuser.observation(
            bodyPoint: analysis?.pose?.bodyPoint,
            humanRects: analysis?.humanRects ?? [],
            zone: zone
        )
        apply(engine.observe(raw, now: now), now: now)
        refresh(now: now)
    }

    private func tick() {
        guard isMonitoring, let engine else { return }
        let now = Date()
        apply(engine.evaluate(now: now), now: now)
        refresh(now: now)
    }

    private func apply(_ effects: [MonitoringEffect], now: Date) {
        for effect in effects {
            switch effect {
            case let .exitStarted(at):
                let event = BedExitEvent(exitTime: at)
                currentEventID = event.id
                history?.add(event)
            case let .returnedToBed(at):
                if let id = currentEventID { history?.setReturn(id: id, at: at) }
                currentEventID = nil
            case let .alert(outFor, since):
                if let id = currentEventID { history?.markAlerted(id: id) }
                lastAlert = now
                sendAlert(outFor: outFor, since: since)
            }
        }
    }

    private func refresh(now: Date) {
        guard let engine else { return }
        state = engine.displayState
        outOfBedSeconds = engine.outOfBedDuration(at: now)
    }

    private func sendAlert(outFor: TimeInterval, since: Date) {
        let defaults = UserDefaults.standard
        let token = defaults.string(forKey: SettingsKey.telegramBotToken) ?? ""
        let chat = defaults.string(forKey: SettingsKey.telegramChatID) ?? ""
        guard !token.isEmpty, !chat.isEmpty else { return }

        let minutes = max(1, Int(outFor / 60))
        let time = since.formatted(date: .omitted, time: .shortened)
        let text = "⚠️ CareCam alert\n\nThe monitored person has been out of bed for about \(minutes) min (since \(time))."

        let service = telegram
        Task {
            try? await service.sendMessage(botToken: token, chatID: chat, text: text)
        }
    }

    private func startTicker() {
        ticker = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tick() }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }
}

struct MonitorView: View {
    @EnvironmentObject private var camera: CameraSessionController
    @EnvironmentObject private var history: HistoryStore
    @StateObject private var viewModel = MonitorViewModel()
    @AppStorage(SettingsKey.privacyModeEnabled) private var privacyMode = SettingsDefault.privacyModeEnabled
    @State private var zone = BedZoneStore.load()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                preview
                statusCard
                metricsRow
                Spacer()
                startStopButton
            }
            .padding()
            .navigationTitle("Monitor")
            .onAppear {
                viewModel.attach(camera: camera, history: history)
                zone = BedZoneStore.load()
                camera.refreshAuthorization()
            }
        }
    }

    private var preview: some View {
        ZStack {
            switch camera.authorizationStatus {
            case .authorized:
                if privacyMode {
                    Rectangle().fill(.black)
                } else {
                    CameraPreview(session: camera.session)
                }
                PoseOverlay(
                    pose: camera.latestAnalysis?.pose,
                    zone: zone,
                    showSkeleton: viewModel.isMonitoring,
                    zoneColor: viewModel.state.tintColor,
                    imageAspect: camera.orientedAspect,
                    humanRects: camera.latestAnalysis?.humanRects ?? []
                )
                if privacyMode {
                    Label("Skeleton only", systemImage: "eye.slash")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.12), in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(8)
                }
            case .notDetermined:
                placeholder(icon: "video", text: "Tap Start Monitoring to enable the camera.")
            default:
                permissionDenied
            }
        }
        .frame(height: 320)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func placeholder(icon: String, text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private var permissionDenied: some View {
        VStack(spacing: 10) {
            Image(systemName: "video.slash")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Camera access is off")
                .font(.headline)
            Text("Enable camera access in Settings to monitor.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }

    private var statusCard: some View {
        HStack(spacing: 12) {
            Image(systemName: viewModel.state.systemImage)
                .font(.title2)
                .foregroundStyle(viewModel.state.tintColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("Current State")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(viewModel.state.displayName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(viewModel.state.tintColor)
            }
            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var metricsRow: some View {
        HStack(spacing: 12) {
            metricTile(
                title: "Out of Bed",
                value: viewModel.isMonitoring ? formattedDuration(viewModel.outOfBedSeconds) : "—",
                systemImage: "timer"
            )
            metricTile(
                title: "Last Alert",
                value: viewModel.lastAlert.map { $0.formatted(date: .omitted, time: .shortened) } ?? "None",
                systemImage: "bell"
            )
        }
    }

    private func metricTile(title: String, value: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.medium))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var startStopButton: some View {
        Button(action: viewModel.toggleMonitoring) {
            Label(
                viewModel.isMonitoring ? "Stop Monitoring" : "Start Monitoring",
                systemImage: viewModel.isMonitoring ? "stop.fill" : "play.fill"
            )
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(viewModel.isMonitoring ? .red : .accentColor)
        .disabled(isCameraBlocked)
    }

    private var isCameraBlocked: Bool {
        switch camera.authorizationStatus {
        case .denied, .restricted: return !viewModel.isMonitoring
        default: return false
        }
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

#Preview {
    MonitorView()
        .environmentObject(CameraSessionController())
        .environmentObject(HistoryStore())
}
