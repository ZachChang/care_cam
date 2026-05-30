import Foundation

/// Errors surfaced by `TelegramAlertService`.
enum TelegramError: LocalizedError {
    case missingCredentials
    case invalidURL
    case invalidResponse
    case apiError(statusCode: Int, description: String)

    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "Enter a Telegram bot token and chat ID before sending."
        case .invalidURL:
            return "Could not build a valid Telegram request URL from the bot token."
        case .invalidResponse:
            return "Received an unexpected response from Telegram."
        case let .apiError(statusCode, description):
            return "Telegram returned an error (\(statusCode)): \(description)"
        }
    }
}

/// Thin wrapper around the Telegram Bot API `sendMessage` endpoint.
///
/// This is the only outbound network call in the app. It sends plain text only —
/// never images, video, or camera data.
struct TelegramAlertService {

    /// Sends a text message to the given chat using the Telegram Bot API.
    func sendMessage(botToken: String, chatID: String, text: String) async throws {
        let token = botToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let chat = chatID.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !token.isEmpty, !chat.isEmpty else {
            throw TelegramError.missingCredentials
        }

        guard
            let encodedToken = token.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
            let url = URL(string: "https://api.telegram.org/bot\(encodedToken)/sendMessage")
        else {
            throw TelegramError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["chat_id": chat, "text": text]
        )

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw TelegramError.invalidResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            let description = Self.parseDescription(from: data) ?? "Unknown error"
            throw TelegramError.apiError(statusCode: http.statusCode, description: description)
        }
    }

    /// Sends a fixed verification message so the caregiver can confirm setup works.
    func sendTestAlert(botToken: String, chatID: String) async throws {
        let text = "✅ CareCam test alert\n\nYour Telegram alerts are configured correctly. You will receive a message here if the monitored person is out of bed longer than your threshold."
        try await sendMessage(botToken: botToken, chatID: chatID, text: text)
    }

    /// Extracts the `description` field from a Telegram error payload, if present.
    private static func parseDescription(from data: Data) -> String? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let description = object["description"] as? String
        else { return nil }
        return description
    }
}
