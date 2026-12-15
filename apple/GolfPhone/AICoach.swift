import Foundation

/// The AI coach. The app sends the coach prompt to a small server (its address
/// is GolfCoachURL in Info.plist) that holds the Anthropic API key and calls
/// Claude, so the key is never inside the app. With no server set, the web app
/// uses its built-in coach rules.
enum AICoach {
    struct Failure: Error { let message: String }

    static var endpoint: URL? {
        guard let s = Bundle.main.object(forInfoDictionaryKey: "GolfCoachURL") as? String, !s.isEmpty else { return nil }
        return URL(string: s)
    }

    static func ask(_ prompt: String, tier: String?) async -> Result<String, Failure> {
        guard let url = endpoint else { return .failure(Failure(message: "not set up")) }
        var req = URLRequest(url: url, timeoutInterval: 40)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = Bundle.main.object(forInfoDictionaryKey: "GolfCoachToken") as? String, !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "X-Golf-Token")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["prompt": prompt, "tier": tier ?? "default",
                                                                    "lang": AppModel.language])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let text = o["text"] as? String, !text.isEmpty else { return .failure(Failure(message: "no answer")) }
            return .success(text)
        } catch {
            return .failure(Failure(message: "offline"))
        }
    }
}
