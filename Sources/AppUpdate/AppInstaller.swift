import AppKit
import Security

package struct AppInstaller: Installer {
    private let app: URL
    private let identifier: String

    package init(app: URL, identifier: String) {
        self.app = app
        self.identifier = identifier
    }

    package func checkPlace() throws {
        let folder = app.deletingLastPathComponent()
        let isReadOnly = try? folder.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly
        guard app.pathExtension == "app", isReadOnly != true, !app.path.contains("/AppTranslocation/") else { throw UpdateError.notInstalled }
        guard FileManager.default.isWritableFile(atPath: folder.path), FileManager.default.isWritableFile(atPath: app.path) else { throw UpdateError.notAllowed }
    }

    package func install(_ image: URL, version: Version) async throws {
        try checkPlace()
        let files = FileManager.default
        guard let folder = try? files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true) else { throw UpdateError.notAllowed }
        defer { try? files.removeItem(at: folder) }

        let disk = files.temporaryDirectory.appendingPathComponent("AudlyUpdate-\(UUID().uuidString)")
        defer { rmdir(disk.path) }
        guard Self.run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-quiet", "-mountpoint", disk.path]) else { throw UpdateError.damaged }
        let copy = folder.appendingPathComponent(app.lastPathComponent)
        let copied = Result {
            let apps = try files.contentsOfDirectory(at: disk, includingPropertiesForKeys: nil).filter { $0.pathExtension == "app" }
            guard apps.count == 1 else { throw UpdateError.wrongApp }
            try files.copyItem(at: apps[0], to: copy)
        }
        if !Self.run("/usr/bin/hdiutil", ["detach", disk.path, "-quiet"]) { _ = Self.run("/usr/bin/hdiutil", ["detach", disk.path, "-force", "-quiet"]) }
        do { try copied.get() } catch { throw error as? UpdateError ?? .notReplaced }

        try verify(copy, version: version)
        do { _ = try files.replaceItemAt(app, withItemAt: copy, options: .usingNewMetadataOnly) } catch { throw UpdateError.notReplaced }
    }

    package func verify(_ copy: URL, version: Version) throws {
        guard let data = try? Data(contentsOf: copy.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == identifier,
              (info["CFBundleShortVersionString"] as? String).flatMap(Version.init) == version,
              isSigned(copy) else { throw UpdateError.wrongApp }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        if let needed = info["LSMinimumSystemVersion"] as? String, let least = Version(needed),
           let own = Version("\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"), own < least {
            throw UpdateError.needsNewerSystem(needed)
        }
    }

    private func isSigned(_ copy: URL) -> Bool {
        var code: SecStaticCode?
        var rule: SecRequirement?
        let checks = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(copy as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString("identifier \"\(identifier)\"" as CFString, [], &rule) == errSecSuccess else { return false }
        return SecStaticCodeCheckValidity(code, checks, rule) == errSecSuccess
    }

    @MainActor package func restart() {
        let wait = "for i in $(seq 100); do kill -0 \"$0\" 2>/dev/null || break; sleep 0.1; done; exec /usr/bin/open \"$1\""
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", wait, String(ProcessInfo.processInfo.processIdentifier), app.path]
        try? helper.run()
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }

    private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
