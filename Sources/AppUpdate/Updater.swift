import Combine
import Foundation

package protocol ReleaseSource: Sendable {
    func latest() async throws -> Release
    func download(_ release: Release, progress: @escaping @Sendable (Double) -> Void) async throws -> URL
}

package protocol Installer: Sendable {
    func checkPlace() throws
    func install(_ image: URL, version: Version) async throws
    @MainActor func restart()
}

@MainActor
package final class Updater: ObservableObject {
    package enum Phase: Equatable, Sendable {
        case idle, checking, upToDate
        case available(Version)
        case downloading(Double)
        case installing
        case failed(UpdateError)
    }

    @Published package private(set) var phase: Phase
    package let page: URL?
    private let current: Version
    private let source: ReleaseSource
    private let installer: Installer
    private var release: Release?

    package init(current: Version, source: ReleaseSource, installer: Installer, page: URL? = nil, phase: Phase = .idle) {
        self.current = current
        self.source = source
        self.installer = installer
        self.page = page
        self.phase = phase
    }

    package convenience init?(app: Bundle) {
        guard let repository = app.infoDictionary?["AudlyRepository"] as? String, let source = GitHub(repository: repository),
              let version = (app.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(Version.init),
              let identifier = app.bundleIdentifier else { return nil }
        self.init(current: version, source: source, installer: AppInstaller(app: app.bundleURL, identifier: identifier),
                  page: URL(string: "https://github.com/\(repository)/releases/latest"))
    }

    private var isBusy: Bool {
        switch phase {
        case .checking, .downloading, .installing: true
        case .idle, .upToDate, .available, .failed: false
        }
    }

    package func check() async {
        guard !isBusy else { return }
        release = nil
        phase = .checking
        do {
            let latest = try await source.latest()
            guard latest.version > current else { return phase = .upToDate }
            release = latest
            phase = .available(latest.version)
        } catch {
            fail(error)
        }
    }

    package func update() async {
        guard !isBusy, let release else { return }
        do {
            try installer.checkPlace()
            phase = .downloading(0)
            let image = try await source.download(release) { [weak self] part in
                Task { @MainActor in self?.downloaded(part) }
            }
            phase = .installing
            do {
                try await installer.install(image, version: release.version)
            } catch {
                try? FileManager.default.removeItem(at: image)
                throw error
            }
            try? FileManager.default.removeItem(at: image)
            installer.restart()
        } catch {
            fail(error)
        }
    }

    package func tryAgain() async {
        if release == nil { await check() } else { await update() }
    }

    package func panelClosed() {
        switch phase {
        case .upToDate, .failed: phase = release.map { .available($0.version) } ?? .idle
        case .idle, .checking, .available, .downloading, .installing: break
        }
    }

    private func downloaded(_ part: Double) {
        guard case .downloading(let before) = phase, part - before >= 0.01 else { return }
        phase = .downloading(min(part, 1))
    }

    private func fail(_ error: Error) {
        phase = .failed(error as? UpdateError ?? .unreachable)
    }
}
