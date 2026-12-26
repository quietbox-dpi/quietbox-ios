import Foundation
import QuietboxFFI

/// Takes ownership of a string returned by the FFI. NULL gives nil.
public func qbTake(_ p: UnsafeMutablePointer<CChar>?) -> String? {
    guard let p else { return nil }
    defer { qb_string_free(p) }
    return String(cString: p)
}

public enum Shared {
    public static let defaultPort: UInt16 = 6767

    /// iOS allows 256 open files by default; the proxy uses four per connection.
    public static func raiseFileLimit() {
        var limit = rlimit()
        guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else { return }
        limit.rlim_cur = max(limit.rlim_cur, min(limit.rlim_max, 4096))
        setrlimit(RLIMIT_NOFILE, &limit)
    }

    /// The entitlements of the provisioning profile, nil if the build has none (unsigned, TrollStore).
    public static let profileEntitlements: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let from = data.range(of: Data("<?xml".utf8)),
              let to = data.range(of: Data("</plist>".utf8)),
              from.lowerBound < to.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: data[from.lowerBound..<to.upperBound], format: nil)
        else { return nil }
        return (plist as? [String: Any])?["Entitlements"] as? [String: Any]
    }()

    /// The App Group container if there is one, the app's Documents otherwise.
    public static let configPath: String = {
        // signing tools may rename the group, so the profile comes first
        let group = (profileEntitlements?["com.apple.security.application-groups"] as? [String])?.first
            ?? "group.io.github.quietbox-dpi.quietbox"
        let files = FileManager.default
        let dir = files.containerURL(forSecurityApplicationGroupIdentifier: group)
            ?? files.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("config.toml").path
    }()
}
