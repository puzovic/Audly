import Foundation

package struct Release: Equatable, Sendable {
    package let version: Version
    package let file: URL
    package let sha256: String

    package init(version: Version, file: URL, sha256: String) {
        self.version = version
        self.file = file
        self.sha256 = sha256
    }

    package init(json: Data) throws {
        struct Answer: Decodable {
            struct Asset: Decodable {
                let name: String
                let browser_download_url: URL
                let digest: String?
            }
            let tag_name: String
            let assets: [Asset]
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: json), let version = Version(answer.tag_name) else { throw UpdateError.unreadable }
        guard let asset = answer.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }) else { throw UpdateError.noDownload(version) }
        let digest = asset.digest?.lowercased() ?? "", kind = "sha256:"
        guard digest.hasPrefix(kind), digest.count == kind.count + 64 else { throw UpdateError.noDownload(version) }
        self.init(version: version, file: asset.browser_download_url, sha256: String(digest.dropFirst(kind.count)))
    }
}

package enum UpdateError: Error, Equatable {
    case offline, unreachable, tooManyRequests, noReleases, unreadable
    case noDownload(Version)
    case damaged, wrongApp
    case needsNewerSystem(String)
    case notInstalled, notAllowed, notReplaced

    package var message: String {
        switch self {
        case .offline: "No internet connection."
        case .unreachable: "Couldn't reach GitHub. Try again later."
        case .tooManyRequests: "GitHub is limiting requests. Try again in an hour."
        case .noReleases: "There are no releases on GitHub yet."
        case .unreadable: "GitHub's answer couldn't be read."
        case .noDownload(let version): "Version \(version) has no download that can be checked."
        case .damaged: "The download was damaged. Nothing was changed."
        case .wrongApp: "The download isn't the expected version of Audly. Nothing was changed."
        case .needsNewerSystem(let system): "The new version needs macOS \(system) or later."
        case .notInstalled: "Move Audly to the Applications folder, open it from there and try again."
        case .notAllowed: "This account can't replace Audly. Download the new version from GitHub."
        case .notReplaced: "The new version couldn't be installed. Download it from GitHub."
        }
    }
}
