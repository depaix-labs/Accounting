import Accounting
import AccountingCompiler
import AccountingV2
import Foundation

/// The books as `ec` read and linked them, in the model of `AccountingV2`: the RGS chart with
/// `ec`'s opening routing, the entities with their ownership, and every entry with lines.
public struct V2Books: Sendable {
    public enum Failure: Error, CustomStringConvertible {
        case account(String, any Error)
        case entity(String, any Error)
        case ownership(String, any Error)
        case entry(Int?, any Error)
        case model(any Error)

        public var description: String {
            switch self {
            case .account(let code, let error): "account \(code): \(error)"
            case .entity(let key, let error): "entity \(key): \(error)"
            case .ownership(let key, let error): "ownership of \(key): \(error)"
            case .entry(let id, let error): "entry \(id.map(String.init) ?? "?"): \(error)"
            case .model(let error): "\(error)"
            }
        }
    }

    public let source: PeriodSource
    public let chart: AccountingV2.Chart
    public let entities: AccountingV2.Entities
    public let ownership: AccountingV2.Ownership.Structure?
    public let ledger: AccountingV2.Ledger
    /// Where `ec` puts profit and opening equity.
    public let equityOpening: AccountingV2.Account.Reference
    /// The v2 reference of every entity `ec` knows.
    public let references: [EntityKey: AccountingV2.Entity.Reference]
    /// Entries without lines (kept with a reason) are left out; they change nothing.
    public let skippedEntries: Int

    public init(_ result: EntryCompileDriver.Result, entity business: BusinessEntity = .vof) throws {
        let source = try PeriodSource(result)
        let compiled = try source.chart.ensuringIndex(enrichNodes: true, strict: false)
        guard let index = compiled.index else { throw Failure.model(AccountStoreError.compiledChartIndexEmpty) }
        let maps = try RGSAssembler.makeMaps(from: compiled)
        let router = RGSOpeningRouter(chart: compiled, index: index, maps: maps, routing: business.periodOpeningRouting)
        let codeByID = Dictionary(uniqueKeysWithValues: compiled.nodes.map { ($0.id, $0.codes.code) })

        func reference(_ code: String) throws -> AccountingV2.Account.Reference {
            do { return try AccountingV2.Account.Reference(code) } catch { throw Failure.account(code, error) }
        }

        // Chart: every RGS node; the economic kind follows from where it sits in RGS.
        var accounts: [AccountingV2.Account] = []
        var parents: [AccountingV2.Account.Reference: AccountingV2.Account.Reference] = [:]
        var roots: [AccountingV2.Account.Reference] = []
        var routes: [AccountingV2.Chart.Behavior.Rule] = []
        for node in compiled.nodes {
            let code = node.codes.code
            do {
                accounts.append(try AccountingV2.Account(.init(
                    code: code,
                    label: node.labels.short.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : node.labels.short,
                    category: node.postable ? Self.category(node, drawings: business.capitalRoots.drawingRootCode) : nil,
                    postable: node.postable
                )))
            } catch {
                throw Failure.account(code, error)
            }
            if let parent = maps.parentById[node.id], let parentCode = codeByID[parent] {
                parents[try reference(code)] = try reference(parentCode)
            } else {
                roots.append(try reference(code))
            }
            if node.postable, maps.kindById[node.id] == .balance {
                let destination = router.destination(for: node.id)
                if destination != node.id, let target = codeByID[destination] {
                    routes.append(.init(source: .account(try reference(code)), destination: .account(try reference(target))))
                }
            }
        }

        guard let equityID = router.equityTarget, let equityCode = codeByID[equityID] else {
            throw Failure.model(AccountStoreError.notFound(code: business.periodOpeningRouting.equityAnchorCode, at: nil))
        }
        let equity = try reference(equityCode)
        // Historical income opens on equity, as `ec`'s opening routing does.
        for root in roots where root.code.hasPrefix("W") {
            routes.append(.init(source: .subtree(root: root, excluding: []), destination: .role(.equity_opening)))
        }

        let chart: AccountingV2.Chart
        do {
            chart = try AccountingV2.Chart(.init(
                accounts: accounts,
                roots: roots,
                parents: parents,
                behavior: .init(
                    carryforward: .mapped(rules: routes, otherwise: .identity),
                    roles: [.equity_opening: equity]
                )
            ))
        } catch {
            throw Failure.model(error)
        }

        // Entities.
        var references: [EntityKey: AccountingV2.Entity.Reference] = [:]
        var entities: [AccountingV2.Entity] = []
        for (key, definition) in result.entities.byFull.sorted(by: { $0.key.identifier(displaying: .fullchain) < $1.key.identifier(displaying: .fullchain) }) {
            do {
                let reference = try AccountingV2.Entity.Reference(
                    class: key.class,
                    family: key.family,
                    alias: AccountingV2.Entity.Alias(name: key.alias.name, variants: key.alias.variant ?? [])
                )
                references[key] = reference
                entities.append(try AccountingV2.Entity(.init(
                    reference: reference,
                    displayName: definition.effectiveDisplayName,
                    details: definition.effectiveDetails,
                    metadata: definition.metadata
                )))
            } catch {
                throw Failure.entity(key.identifier(displaying: .fullchain), error)
            }
        }
        let registry: AccountingV2.Entities
        do {
            registry = try AccountingV2.Entities(entities)
        } catch {
            throw Failure.model(error)
        }

        // Ownership.
        var histories: [AccountingV2.Ownership.History] = []
        var collapsing: Set<AccountingV2.Entity.Reference> = []
        for (key, definition) in result.entities.byFull {
            guard let timeline = definition.ownership, let owner = references[key] else { continue }
            let name = key.identifier(displaying: .fullchain)
            do {
                func state(_ state: OwnershipState) throws -> AccountingV2.Ownership.State {
                    try AccountingV2.Ownership.State(effectiveFrom: state.date, share: state.share, details: state.details)
                }
                let changes = try timeline.changes.map { change in
                    try AccountingV2.Ownership.Change(
                        state: state(change.state),
                        divisions: try change.divisions.map { division in
                            let recipient = try result.entities.resolve(division.owner, at: nil).key
                            guard let target = references[recipient] else { throw EntityStoreError.notFound(ref: division.owner.printable) }
                            return AccountingV2.Ownership.Division(recipient: target, share: division.share)
                        }
                    )
                }
                histories.append(try AccountingV2.Ownership.History(owner: owner, initial: state(timeline.start), changes: changes))
                if timeline.collapses { collapsing.insert(owner) }
            } catch {
                throw Failure.ownership(name, error)
            }
        }
        let ownership: AccountingV2.Ownership.Structure?
        if histories.isEmpty {
            ownership = nil
        } else {
            do {
                ownership = try AccountingV2.Ownership.Structure(.init(
                    portfolio: AccountingV2.Ownership.Portfolio(entities: registry, histories: histories),
                    collapsing: collapsing
                ))
            } catch {
                throw Failure.model(error)
            }
        }

        // Journal: every linked entry with lines.
        let sorts = Dictionary(result.entries.compactMap { entry in entry.id.map { ($0, entry.sort) } }, uniquingKeysWith: { first, _ in first })
        var journal: [AccountingV2.Entry] = []
        var skipped = 0
        for entry in result.linked {
            guard entry.lines.count >= 2 else {
                skipped += 1
                continue
            }
            do {
                let lines = try entry.lines.map { line in
                    try AccountingV2.Entry.Line(.init(
                        account: reference(line.account.code),
                        entity: references[line.entity]!,
                        direction: line.direction == .debit ? .debit : .credit,
                        amount: line.amount.value,
                        chart: chart,
                        entities: registry
                    ))
                }
                let details = entry.details?.trimmingCharacters(in: .whitespacesAndNewlines)
                journal.append(try AccountingV2.Entry(.init(
                    id: AccountingV2.Entry.ID(entry.id ?? 0),
                    date: entry.date,
                    lines: lines,
                    sort: sorts[entry.id ?? 0].flatMap { $0 } == .adjusting ? .adjusting : .regular,
                    details: details?.isEmpty == false ? details : nil,
                    metadata: entry.metadata
                )))
            } catch {
                throw Failure.entry(entry.id, error)
            }
        }
        do {
            self.ledger = try AccountingV2.Ledger(.init(journal: AccountingV2.Journal(.init(
                entries: journal, chart: chart, entities: registry
            ))))
        } catch {
            throw Failure.model(error)
        }

        self.source = source
        self.chart = chart
        self.entities = registry
        self.ownership = ownership
        self.equityOpening = equity
        self.references = references
        self.skippedEntries = skipped
    }

    /// RGS: under B, `BEiv` is equity and `BVrz`, `BLas`, `BSch` are liabilities; under W, an
    /// account that is credited by nature is revenue, otherwise an expense.
    /// Private drawings (`BEivKapPro` for a VOF) are V2's dividends: owners take them out of equity.
    static func category(_ node: RGSNode, drawings: String) -> AccountingV2.AccountCategory {
        let code = node.codes.code
        if code.hasPrefix(drawings) { return .dividends }
        if code.hasPrefix("B") {
            if code.hasPrefix("BEiv") { return .equity }
            if ["BVrz", "BLas", "BSch"].contains(where: code.hasPrefix) { return .liabilities }
            return .assets
        }
        return node.direction == .credit ? .revenue : .expenses
    }
}
