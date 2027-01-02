import Foundation
import Testing
@testable import AppUpdate

private func v(_ text: String) -> Version { Version(text)! }
private let digest = String(repeating: "ab", count: 32)

private func json(tag: String = "v1.1.0", file: String = "Audly-1.1.0.dmg", digest: String? = "sha256:" + digest) -> Data {
    let hash = digest.map { "\"\($0)\"" } ?? "null"
    return Data("""
    {"tag_name": "\(tag)", "draft": false, "assets": [
      {"name": "notes.txt", "browser_download_url": "https://example.com/notes.txt", "digest": "sha256:00"},
      {"name": "\(file)", "browser_download_url": "https://example.com/\(file)", "digest": \(hash)}]}
    """.utf8)
}

@Suite struct Versions {
    @Test func compareByNumber() {
        #expect(v("1.0.0") < v("1.0.1") && v("1.9.0") < v("1.10.0") && v("1.9.9") < v("2.0"))
        #expect(v("v1.1.0") == v("1.1") && !(v("1.1") < v("1.1.0")) && v("v1.1.0").description == "1.1.0")
    }

    @Test(arguments: ["", "v", "latest", "1.", "1..2", "1.0-beta", "1.2.3.4.5", "-1", "99999999999999999999"]) func refuseOtherText(text: String) {
        #expect(Version(text) == nil)
    }
}

@Suite struct Releases {
    @Test func readsTheDiskImage() throws {
        let release = try Release(json: json())
        #expect(release == Release(version: v("1.1.0"), file: URL(string: "https://example.com/Audly-1.1.0.dmg")!, sha256: digest))
    }

    @Test func refusesWhatItCannotCheck() {
        #expect(throws: UpdateError.noDownload(v("1.1.0"))) { try Release(json: json(digest: nil)) }
        #expect(throws: UpdateError.noDownload(v("1.1.0"))) { try Release(json: json(digest: "md5:1234")) }
        #expect(throws: UpdateError.noDownload(v("1.1.0"))) { try Release(json: json(file: "Audly.zip")) }
        #expect(throws: UpdateError.unreadable) { try Release(json: json(tag: "newest")) }
        #expect(throws: UpdateError.unreadable) { try Release(json: Data("<html>".utf8)) }
    }

    @Test func needsAnOwnerAndAName() {
        #expect(GitHub(repository: "owner/Audly") != nil)
        for name in ["", "Audly", "/Audly", "owner/", "a/b/c"] { #expect(GitHub(repository: name) == nil, "\(name)") }
    }
}

private final class Fake: ReleaseSource, Installer, @unchecked Sendable {
    var version = "1.1.0"
    var checkFails: Error?, placeFails: Error?, downloadFails: Error?, installFails: Error?
    private(set) var steps: [String] = []
    private(set) var image: URL?

    func latest() async throws -> Release {
        steps.append("latest")
        if let checkFails { throw checkFails }
        return Release(version: v(version), file: URL(string: "https://example.com/a.dmg")!, sha256: digest)
    }

    func download(_ release: Release, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        steps.append("download")
        if let downloadFails { throw downloadFails }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: file)
        image = file
        return file
    }

    func checkPlace() throws { if let placeFails { throw placeFails } }

    func install(_ image: URL, version: Version) async throws {
        steps.append("install \(version)")
        if let installFails { throw installFails }
    }

    func restart() { steps.append(image.map { FileManager.default.fileExists(atPath: $0.path) } == true ? "restart, download left behind" : "restart") }
}

@MainActor
@Suite struct Updating {
    private let fake = Fake()
    private var updater: Updater

    init() { updater = Updater(current: v("1.0.0"), source: fake, installer: fake) }

    @Test func installsANewerVersionOnlyWhenAsked() async {
        await updater.update()
        #expect(fake.steps.isEmpty && updater.phase == .idle)
        await updater.check()
        #expect(updater.phase == .available(v("1.1.0")) && fake.steps == ["latest"])
        await updater.update()
        #expect(fake.steps == ["latest", "download", "install 1.1.0", "restart"])
    }

    @Test(arguments: ["1.0.0", "1.0", "0.9.9"]) func neverGoesBack(version: String) async {
        fake.version = version
        await updater.check()
        #expect(updater.phase == .upToDate)
        await updater.update()
        #expect(fake.steps == ["latest"])
    }

    @Test func explainsFailuresAndTriesAgain() async {
        fake.checkFails = UpdateError.offline
        await updater.check()
        #expect(updater.phase == .failed(.offline))
        fake.checkFails = nil
        await updater.tryAgain()
        #expect(updater.phase == .available(v("1.1.0")))

        fake.placeFails = UpdateError.notInstalled
        await updater.update()
        #expect(updater.phase == .failed(.notInstalled) && !fake.steps.contains("download"), "nothing is downloaded when it can't be installed")
        fake.placeFails = nil
        fake.downloadFails = UpdateError.damaged
        await updater.tryAgain()
        #expect(updater.phase == .failed(.damaged) && !fake.steps.contains("restart"))
        fake.downloadFails = nil
        fake.installFails = UpdateError.wrongApp
        await updater.tryAgain()
        #expect(updater.phase == .failed(.wrongApp) && !fake.steps.contains("restart"))
        #expect(!FileManager.default.fileExists(atPath: fake.image!.path))
        fake.installFails = nil
        await updater.tryAgain()
        #expect(fake.steps.last == "restart")
    }

    @Test func closingThePanelClearsOldMessages() async {
        fake.version = "1.0.0"
        await updater.check()
        updater.panelClosed()
        #expect(updater.phase == .idle)
        fake.version = "1.1.0"
        await updater.check()
        updater.panelClosed()
        #expect(updater.phase == .available(v("1.1.0")), "a found version stays")
        fake.downloadFails = UpdateError.offline
        await updater.update()
        updater.panelClosed()
        #expect(updater.phase == .available(v("1.1.0")))
    }
}

@Suite struct Installing {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AudlyTests-\(UUID().uuidString)")

    private func run(_ tool: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0, "\(tool)")
    }

    private func app(_ place: String, version: String, id: String = "app.audly.test", system: String = "14.0", signed: Bool = true) throws -> URL {
        let app = folder.appendingPathComponent(place)
        let binaries = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: binaries, withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: binaries.appendingPathComponent("Test").path)
        let info: [String: String] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleExecutable": "Test",
                                      "CFBundlePackageType": "APPL", "LSMinimumSystemVersion": system]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
        if signed { try run("/usr/bin/codesign", "--force", "--sign", "-", "--identifier", id, app.path) }
        return app
    }

    private func version(of app: URL) -> String? {
        (NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"]) as? String
    }

    @Test func replacesTheAppFromADiskImage() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let installed = try app("Applications/Test.app", version: "1.0.0")
        _ = try app("image/Test.app", version: "1.1.0")
        let image = folder.appendingPathComponent("Test.dmg")
        try run("/usr/bin/hdiutil", "create", "-quiet", "-volname", "Audly Test", "-srcfolder", folder.appendingPathComponent("image").path, "-format", "UDZO", image.path)
        let installer = AppInstaller(app: installed, identifier: "app.audly.test")

        await #expect(throws: UpdateError.wrongApp) { try await installer.install(image, version: v("1.2.0")) }
        #expect(version(of: installed) == "1.0.0", "a wrong version changes nothing")
        try await installer.install(image, version: v("1.1.0"))
        #expect(version(of: installed) == "1.1.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: installed.deletingLastPathComponent().path) == ["Test.app"])
        try Data("not an image".utf8).write(to: image)
        await #expect(throws: UpdateError.damaged) { try await installer.install(image, version: v("1.3.0")) }
        #expect(version(of: installed) == "1.1.0")
    }

    @Test func acceptsOnlyTheRightApp() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let installer = AppInstaller(app: folder.appendingPathComponent("Test.app"), identifier: "app.audly.test")
        try installer.verify(app("good/Test.app", version: "1.1.0"), version: v("1.1.0"))
        let changed = try app("changed/Test.app", version: "1.1.0")
        try Data("changed".utf8).write(to: changed.appendingPathComponent("Contents/MacOS/Test"))
        for wrong in [changed, try app("id/Test.app", version: "1.1.0", id: "app.other"), try app("old/Test.app", version: "1.0.0"),
                      try app("unsigned/Test.app", version: "1.1.0", signed: false), folder.appendingPathComponent("missing.app")] {
            #expect(throws: UpdateError.wrongApp, "\(wrong.path)") { try installer.verify(wrong, version: v("1.1.0")) }
        }
        let newer = try app("newer/Test.app", version: "1.1.0", system: "99.0")
        #expect(throws: UpdateError.needsNewerSystem("99.0")) { try installer.verify(newer, version: v("1.1.0")) }
    }

    @Test func refusesPlacesItCannotChange() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: UpdateError.notAllowed) { try AppInstaller(app: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"), identifier: "x").checkPlace() }
        #expect(throws: UpdateError.notInstalled) {
            try AppInstaller(app: URL(fileURLWithPath: "/private/var/folders/AppTranslocation/1/d/Audly.app"), identifier: "x").checkPlace()
        }
        try AppInstaller(app: app("Test.app", version: "1.0.0"), identifier: "app.audly.test").checkPlace()
    }
}
