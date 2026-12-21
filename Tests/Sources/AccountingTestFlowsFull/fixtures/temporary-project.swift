import AccountingCompiler
import Foundation

/// A fixture project in a temporary folder: the example's config, overlaid with the
/// fixture's own config, and only the fixture's entries.
struct TemporaryProject {
    let root: URL

    init(
        fixture: String
    ) throws {
        let fixtures = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
        let source = fixtures.appendingPathComponent(fixture, isDirectory: true)
        let example = fixtures.appendingPathComponent("accounting-example", isDirectory: true)
        let files = FileManager.default

        self.root = files.temporaryDirectory.appendingPathComponent(
            "accounting-\(fixture)-\(UUID().uuidString)",
            isDirectory: true
        )

        try files.createDirectory(at: root, withIntermediateDirectories: true)
        try files.copyItem(
            at: example.appendingPathComponent("config"),
            to: root.appendingPathComponent("config")
        )
        try files.copyItem(
            at: source.appendingPathComponent("entries"),
            to: root.appendingPathComponent("entries")
        )

        let transactions = source.appendingPathComponent("transactions")
        if files.fileExists(atPath: transactions.path) {
            try files.copyItem(
                at: transactions,
                to: root.appendingPathComponent("transactions")
            )
        }

        guard source != example else {
            return
        }

        let entities = source.appendingPathComponent("config/entities")
        for folder in try files.contentsOfDirectory(at: entities, includingPropertiesForKeys: nil) {
            try files.copyItem(
                at: folder,
                to: root.appendingPathComponent("config/entities/\(folder.lastPathComponent)")
            )
        }
    }

    func compile() async throws -> EntryCompileDriver.Result {
        try await EntryCompileDriver.compile(
            project: EntryCompilerProject(root: root),
            setting: CompileDriveSetting(loc_trace: false)
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
