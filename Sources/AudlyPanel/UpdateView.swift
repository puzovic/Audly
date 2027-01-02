import AppUpdate
import SwiftUI

struct UpdateView: View {
    @ObservedObject var updater: Updater

    var body: some View {
        switch updater.phase {
        case .idle: button("Check for Updates") { await updater.check() }
        case .checking: busy("Checking…")
        case .upToDate: Text("You have the latest version").foregroundStyle(.secondary)
        case .available(let version):
            Button("Update to \(version.description)") { Task { await updater.update() } }.buttonStyle(.borderedProminent).controlSize(.small)
        case .downloading(let part): busy("Downloading \(Int(part * 100))%").monospacedDigit()
        case .installing: busy("Installing…")
        case .failed(let error):
            VStack(alignment: .leading, spacing: 2) {
                Text(error.message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    button("Try Again") { await updater.tryAgain() }
                    if let page = updater.page { Button("Open GitHub") { NSWorkspace.shared.open(page) }.buttonStyle(.link).foregroundStyle(Color.accentColor) }
                }
            }
        }
    }

    private func button(_ title: String, _ action: @escaping @MainActor () async -> Void) -> some View {
        Button(title) { Task { await action() } }.buttonStyle(.link).foregroundStyle(Color.accentColor)
    }

    private func busy(_ text: String) -> some View {
        HStack(spacing: 5) {
            ProgressView().controlSize(.mini)
            Text(text).foregroundStyle(.secondary)
        }
    }
}
