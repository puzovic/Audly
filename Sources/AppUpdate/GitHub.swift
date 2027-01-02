import CryptoKit
import Foundation

package struct GitHub: ReleaseSource {
    private let address: URL
    private let session: URLSession

    package init?(repository: String) {
        let parts = repository.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }), let address = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else { return nil }
        self.init(address: address)
    }

    package init(address: URL) {
        self.address = address
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForRequest = 20
        settings.httpAdditionalHeaders = ["User-Agent": "Audly"]
        session = URLSession(configuration: settings)
    }

    package func latest() async throws -> Release {
        var request = URLRequest(url: address)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await reach { try await session.data(for: request) }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return try Release(json: data)
        case 404: throw UpdateError.noReleases
        case 403, 429: throw UpdateError.tooManyRequests
        default: throw UpdateError.unreachable
        }
    }

    package func download(_ release: Release, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let watcher = Watcher(progress)
        let (file, response) = try await reach { try await session.download(from: release.file, delegate: watcher) }
        let image = FileManager.default.temporaryDirectory.appendingPathComponent("Audly-\(UUID().uuidString).dmg")
        do { try FileManager.default.moveItem(at: file, to: image) } catch { throw UpdateError.notReplaced }
        do {
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.unreachable }
            guard try Self.sha256(of: image) == release.sha256 else { throw UpdateError.damaged }
        } catch {
            try? FileManager.default.removeItem(at: image)
            throw error
        }
        return image
    }

    package static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let part = try handle.read(upToCount: 1 << 20), !part.isEmpty { hash.update(data: part) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func reach<Value>(_ action: () async throws -> Value) async throws -> Value {
        do {
            return try await action()
        } catch let error as URLError where [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains(error.code) {
            throw UpdateError.offline
        } catch {
            throw UpdateError.unreachable
        }
    }

    private final class Watcher: NSObject, URLSessionTaskDelegate {
        private let progress: @Sendable (Double) -> Void
        private var observation: NSKeyValueObservation?

        init(_ progress: @escaping @Sendable (Double) -> Void) { self.progress = progress }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            observation = task.progress.observe(\.fractionCompleted) { [progress] value, _ in progress(value.fractionCompleted) }
        }
    }
}
