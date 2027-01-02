import AppKit

@MainActor
final class Report {
    private let file: URL
    private var lines: [String] = []

    init(file: URL) { self.file = file }

    func add(_ line: String) {
        lines.append(line)
        try? (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    func finish(_ result: String) {
        add("RESULT \(result)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSApp.terminate(nil) }
    }
}
