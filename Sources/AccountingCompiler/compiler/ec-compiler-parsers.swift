import Accounting
import AccountingParsers
import Foundation
import plate

public struct EntryCompilerParsers: Sendable {
    public let makeSettings: @Sendable (_ root: URL) throws -> EntryCompilerSettings

    public init(
        makeSettings: @Sendable @escaping (_ root: URL) throws -> EntryCompilerSettings
    ) {
        self.makeSettings = makeSettings
    }

    public static var `default`: EntryCompilerParsers {
        .init(
            makeSettings: { try EntryCompilerSettingsLoader.load(from: $0) }
        )
    }
}
