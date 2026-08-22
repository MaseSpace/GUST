import Foundation
import GustKit

/// Installs the privileged engine.
///
/// With a Developer ID this would be `SMJobBless`. Without one, the honest path
/// is a LaunchDaemon dropped into place behind a single admin prompt — the same
/// approach the app's uninstaller reverses exactly.
enum Installer {
    enum InstallError: LocalizedError {
        case helperMissing
        case scriptFailed(String)
        case cancelled

        var errorDescription: String? {
            switch self {
            case .helperMissing: return "The engine binary is missing from the app bundle."
            case .cancelled: return "Authorization was cancelled."
            case .scriptFailed(let s): return s
            }
        }
    }

    /// `Gust.app/Contents/Library/gustd`
    static var bundledHelper: URL? {
        let u = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/gustd")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    static var isInstalled: Bool { GustClient.isInstalled }

    static func install() throws {
        guard let src = bundledHelper else { throw InstallError.helperMissing }
        let plist = launchdPlist()
        let tmp = FileManager.default.temporaryDirectory
        let plistURL = tmp.appendingPathComponent("com.gust.gustd.plist")
        try plist.write(to: plistURL, atomically: true, encoding: .utf8)

        let script = """
        set -e
        mkdir -p /Library/PrivilegedHelperTools
        cp -f '\(src.path)' '\(GustPaths.helper)'
        chown root:wheel '\(GustPaths.helper)'
        chmod 744 '\(GustPaths.helper)'
        cp -f '\(plistURL.path)' '\(GustPaths.daemonPlist)'
        chown root:wheel '\(GustPaths.daemonPlist)'
        chmod 644 '\(GustPaths.daemonPlist)'
        launchctl bootout system/\(GustPaths.label) 2>/dev/null || true
        launchctl bootstrap system '\(GustPaths.daemonPlist)'
        """
        try runPrivileged(script, reason: "GUST needs administrator access to take control of your fans.")
    }

    static func uninstall() throws {
        let script = """
        launchctl bootout system/\(GustPaths.label) 2>/dev/null || true
        rm -f '\(GustPaths.daemonPlist)'
        rm -f '\(GustPaths.helper)'
        rm -f '\(GustPaths.socket)'
        """
        try runPrivileged(script, reason: "GUST needs administrator access to remove its engine.")
    }

    private static func runPrivileged(_ script: String, reason: String) throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("gust-\(UUID().uuidString).sh")
        try script.write(to: tmp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let osa = "do shell script \"/bin/sh \(tmp.path.replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"
        var err: NSDictionary?
        guard let apple = NSAppleScript(source: osa) else {
            throw InstallError.scriptFailed("Couldn't build the install script.")
        }
        apple.executeAndReturnError(&err)
        if let err {
            let n = err["NSAppleScriptErrorNumber"] as? Int ?? 0
            if n == -128 { throw InstallError.cancelled }
            throw InstallError.scriptFailed(err["NSAppleScriptErrorMessage"] as? String ?? "Install failed.")
        }
    }

    private static func launchdPlist() -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key><string>\(GustPaths.label)</string>
            <key>ProgramArguments</key>
            <array><string>\(GustPaths.helper)</string></array>
            <key>RunAtLoad</key><true/>
            <key>KeepAlive</key><true/>
            <key>ProcessType</key><string>Interactive</string>
            <key>StandardOutPath</key><string>\(GustPaths.logFile)</string>
            <key>StandardErrorPath</key><string>\(GustPaths.logFile)</string>
        </dict>
        </plist>
        """
    }
}
