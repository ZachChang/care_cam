import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.alertThresholdMinutes) private var alertThresholdMinutes = SettingsDefault.alertThresholdMinutes
    @AppStorage(SettingsKey.outOfBedConfirmSeconds) private var outOfBedConfirmSeconds = SettingsDefault.outOfBedConfirmSeconds
    @AppStorage(SettingsKey.returnToBedConfirmSeconds) private var returnToBedConfirmSeconds = SettingsDefault.returnToBedConfirmSeconds
    @AppStorage(SettingsKey.telegramBotToken) private var telegramBotToken = ""
    @AppStorage(SettingsKey.telegramChatID) private var telegramChatID = ""
    @AppStorage(SettingsKey.privacyModeEnabled) private var privacyModeEnabled = SettingsDefault.privacyModeEnabled
    @AppStorage(SettingsKey.lowLightBoost) private var lowLightBoost = SettingsDefault.lowLightBoost

    @State private var isSendingTest = false
    @State private var alertItem: AlertItem?

    private let telegram = TelegramAlertService()

    var body: some View {
        NavigationStack {
            Form {
                alertTimingSection
                telegramSection
                cameraSection
                privacySection
            }
            .navigationTitle("Settings")
            .alert(item: $alertItem) { item in
                Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("OK")))
            }
        }
    }

    private var alertTimingSection: some View {
        Section {
            Stepper(value: $alertThresholdMinutes, in: 1...120) {
                labeledValue("Bed-exit alert threshold", "\(alertThresholdMinutes) min")
            }
            Stepper(value: $outOfBedConfirmSeconds, in: 1...120) {
                labeledValue("Out-of-bed confirmation", "\(outOfBedConfirmSeconds) s")
            }
            Stepper(value: $returnToBedConfirmSeconds, in: 1...120) {
                labeledValue("Return-to-bed confirmation", "\(returnToBedConfirmSeconds) s")
            }
        } header: {
            Text("Alert Timing")
        } footer: {
            Text("An alert is sent if the person stays out of the bed zone longer than the threshold. The confirmation windows debounce brief movements before a state change is registered.")
        }
    }

    private var telegramSection: some View {
        Section {
            TextField("Bot token", text: $telegramBotToken)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.callout.monospaced())
            TextField("Chat ID", text: $telegramChatID)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numbersAndPunctuation)
                .font(.callout.monospaced())

            Button {
                Task { await sendTestAlert() }
            } label: {
                HStack {
                    Label("Test Telegram Alert", systemImage: "paperplane")
                    Spacer()
                    if isSendingTest {
                        ProgressView()
                    }
                }
            }
            .disabled(isSendingTest || telegramBotToken.isEmpty || telegramChatID.isEmpty)
        } header: {
            Text("Telegram Alerts")
        } footer: {
            Text("Create a bot with @BotFather to get a token, then message your bot and use the chat ID it reports. Stored in UserDefaults for the MVP — not secure storage.")
        }
    }

    private var cameraSection: some View {
        Section {
            Toggle("Low-light boost", isOn: $lowLightBoost)
        } header: {
            Text("Camera")
        } footer: {
            Text("Brightens dark frames before pose detection to improve reliability at night. Detection in near-total darkness is still limited — a dim night light aimed near the bed helps a lot.")
        }
    }

    private var privacySection: some View {
        Section {
            Toggle("Skeleton-only view", isOn: $privacyModeEnabled)
        } header: {
            Text("Privacy")
        } footer: {
            Text("Hides the raw camera image on the Monitor screen and shows only the detected pose skeleton. The skeleton is always drawn either way. Raw video is never stored or uploaded.")
        }
    }

    private func labeledValue(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func sendTestAlert() async {
        isSendingTest = true
        defer { isSendingTest = false }
        do {
            try await telegram.sendTestAlert(botToken: telegramBotToken, chatID: telegramChatID)
            alertItem = AlertItem(title: "Sent", message: "Check Telegram for the test message.")
        } catch {
            alertItem = AlertItem(title: "Failed", message: error.localizedDescription)
        }
    }
}

/// Identifiable wrapper so a single `.alert(item:)` can present success or failure.
private struct AlertItem: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

#Preview {
    SettingsView()
}
