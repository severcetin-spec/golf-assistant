import Foundation

/// Keeps a native copy of everything the web app saves (rounds, scorecards,
/// club distances, green set-ups). The web view's own storage can be cleared by
/// iOS; this copy lives in the app's Documents folder, which is part of the
/// iPhone's iCloud backup, and is also mirrored to iCloud key-value storage so a
/// new iPhone signed in to the same Apple Account gets the rounds back.
final class DataVault {
    static let shared = DataVault()
    static let prefix = "golfproto:"

    private(set) var values: [String: String] = [:]   // localStorage key -> JSON text
    private let fileURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("golf-data.json")
    private let cloud = NSUbiquitousKeyValueStore.default
    private var saveWork: DispatchWorkItem?
    /// Called on the main queue whenever the saved rounds change.
    var onChange: (() -> Void)?

    private init() {
        if let d = try? Data(contentsOf: fileURL), let v = try? JSONDecoder().decode([String: String].self, from: d) {
            values = v
        } else {
            cloud.synchronize()
            if let d = cloud.data(forKey: "vault"), let v = try? JSONDecoder().decode([String: String].self, from: d) { values = v }
        }
    }

    /// From the web app: `value` nil means the key was removed.
    func set(_ key: String, _ value: String?) {
        guard key.hasPrefix(Self.prefix), !key.hasPrefix(Self.prefix + "wx:") else { return }   // weather cache is not worth keeping
        if values[key] == value { return }
        values[key] = value
        scheduleSave()
        DispatchQueue.main.async { self.onChange?() }
    }

    func json(_ name: String) -> Any? {
        guard let s = values[Self.prefix + name], let d = s.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: d)
    }

    /// Script run before the page loads: puts back anything the web view lost.
    var restoreScript: String {
        guard let d = try? JSONEncoder().encode(values), let s = String(data: d, encoding: .utf8) else { return "" }
        return "(function(){try{var d=\(s);for(var k in d){if(localStorage.getItem(k)===null&&d[k]!=null)localStorage.setItem(k,d[k]);}}catch(e){}})();"
    }

    /// The whole archive as a file the player can keep or share.
    func exportFile() -> URL? {
        var out: [String: Any] = ["app": "golf-assistant"]
        out["rounds"] = json("rounds") ?? []
        out["fixes"] = json("fixes") ?? [:]
        out["carry"] = json("carry") ?? NSNull()
        var sc: [String: Any] = [:]
        for (k, _) in values where k.hasPrefix(Self.prefix + "sc:") { sc[String(k.dropFirst((Self.prefix + "sc:").count))] = json(String(k.dropFirst(Self.prefix.count))) }
        out["scorecards"] = sc
        guard let d = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted]) else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("golf-rounds-\(f.string(from: Date())).json")
        try? d.write(to: url)
        return url
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = w
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1, execute: w)
    }
    private func saveNow() {
        guard let d = try? JSONEncoder().encode(values) else { return }
        try? d.write(to: fileURL, options: .atomic)
        // iCloud key-value storage holds up to 1 MB; past that the backup file above still has everything
        if d.count < 900_000 { cloud.set(d, forKey: "vault"); cloud.synchronize() }
    }
}
