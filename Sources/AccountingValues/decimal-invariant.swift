import Foundation
import Primitives

/// An invariant around a number, which is written as that number.
///
/// Coders write a `Decimal` as a number only through a single value container, and the coding that
/// `CodableInvariant` gives doesn't use one.
public protocol DecimalInvariant: CodableInvariant where Raw == Decimal {}

public extension DecimalInvariant {
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(Decimal.self)

        do {
            try self.init(raw)
        } catch {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid \(Self.self): \(error)"
            )
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(raw)
    }
}
