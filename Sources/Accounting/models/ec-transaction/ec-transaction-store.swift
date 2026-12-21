import Foundation
import Position

public struct TransactionStore: Codable, Sendable {
    public let byID: [TransactionKey: Transaction]

    public init(_ txs: [Transaction]) throws {
        var m: [TransactionKey: Transaction] = [:]
        for t in txs {
            let k = TransactionKey(t.id)
            if m.updateValue(t, forKey: k) != nil { throw TransactionStoreError.duplicateID(t.id) }
        }
        self.byID = m
    }

    @inlinable
    public func resolve(id: Int, at loc: Position?) throws -> Transaction {
        guard let t = byID[TransactionKey(id)] else {
            throw TransactionStoreError.notFound(id: id, at: loc)
        }
        return t
    }

    @inlinable
    public func resolveAll(ids: [Int], at loc: Position?) throws -> [TransactionKey] {
        try ids.map { i in
            guard byID[TransactionKey(i)] != nil else {
                throw TransactionStoreError.notFound(id: i, at: loc)
            }
            return TransactionKey(i)
        }
    }

    public var all: [Transaction] { Array(byID.values) }
    public var count: Int { byID.count }
}

public struct TransactionStoreBuilder {
    private var map: [TransactionKey: Transaction] = [:]
    public init() {}

    public mutating func add(_ t: Transaction) throws {
        let k = TransactionKey(t.id)
        if map[k] != nil { throw TransactionStoreError.duplicateID(t.id) }
        map[k] = t
    }

    public mutating func addAll(_ ts: [Transaction]) throws {
        for t in ts { try add(t) }
    }

    public func freeze() throws -> TransactionStore { try TransactionStore(Array(map.values)) }
}

