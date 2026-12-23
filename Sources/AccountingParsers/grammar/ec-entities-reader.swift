import Accounting
import Foundation
import GrammarParsing
import Position
import Primitives

/// Reads `config/entities/**.ec` with `ECGrammar.entities()`. Class and family come from the folder
/// a file is in when `use alias` doesn't give them.
public struct ECEntitiesReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.entities())
    }

    public let timeZone: TimeZone

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    public func read(
        _ source: String,
        file: URL? = nil
    ) throws -> [EntityDef] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: file?.path)
        let (inferredClass, inferredFamily) = file.map(inferClassFamily) ?? (nil, nil)
        return try root.all("entity").flatMap {
            try entity($0, inferredClass: inferredClass, inferredFamily: inferredFamily, in: syntax)
        }
    }

    private func entity(
        _ node: Node,
        inferredClass: String?,
        inferredFamily: String?,
        in syntax: ECSyntax
    ) throws -> [EntityDef] {
        var key: EntityKey?
        var displayName: String?
        var details: String?
        var metadata: [String: String] = [:]
        var depreciation: DepreciationDeclaration?
        var extra: [EntityDef] = []
        var ownershipStart: OwnershipState?
        var ownershipChanges: [OwnershipChange]?
        var ownershipPlace: Node?
        var collapses = false

        for item in node.all("entity_item").compactMap(\.children.first) {
            switch item.name {
            case "use_alias":
                let segments = ECValues.segments(item.child("path")!)
                let ref = try ECValues.entity(item, in: syntax)
                let `class` = ref.class ?? inferredClass
                let family = ref.family ?? inferredFamily
                let hint = _entityPathHint(fileURL: nil, inferredClass: inferredClass, inferredFamily: inferredFamily)
                guard let `class` else {
                    throw InferenceError.missingEntityClass(
                        alias: ref.alias.string,
                        filePathHint: hint.replacingOccurrences(of: "<family>", with: family ?? "<family>"),
                        location: syntax.position(item)
                    )
                }
                guard let family else {
                    throw InferenceError.missingEntityFamily(
                        alias: ref.alias.string,
                        filePathHint: hint.replacingOccurrences(of: "<class>", with: `class`),
                        location: syntax.position(item)
                    )
                }
                _ = segments
                key = try EntityKey(class: `class`, family: family, alias: ref.alias)

            case "type_directive":
                metadata["type"] = item.field("value")?.text

            case "domain_directive":
                metadata["domain"] = item.field("value")?.text

            case "content":
                for (path, value) in zip(item.all("path"), item.fields("value")) {
                    metadata["content." + ECValues.segments(path).joined(separator: ".")] = ECValues.printed(value.text ?? "")
                }

            case "ownership":
                guard ownershipStart == nil else { throw syntax.fail("An entity has one ownership block.", at: item) }
                ownershipPlace = item
                ownershipStart = try ownershipState(item, details: nil, in: syntax)

            case "rollforward":
                guard ownershipChanges == nil else { throw syntax.fail("An entity has one rollforward block.", at: item) }
                ownershipPlace = item
                ownershipChanges = try item.all("change").map { try change($0, in: syntax) }

            case "free_text":
                let (keyword, text) = ECValues.freeText(item)
                switch keyword {
                case "display": displayName = text
                case "details":
                    details = text
                    metadata["details"] = text
                default:
                    throw syntax.fail("Expected use alias, display, details, metadata, depreciation, ownership, variant or unit, but found '\(keyword)'.", at: item)
                }

            case "metadata":
                metadata.merge(try ECMetadata.read(item, in: syntax)) { $1 }

            case "depreciation":
                depreciation = try self.depreciation(item, in: syntax)

            case "variant":
                guard let key else { throw syntax.fail("Write use alias before a variant.", at: item) }
                extra += try variant(item, base: key, in: syntax)

            case "unit":
                guard let key else { throw syntax.fail("Write use alias before a unit.", at: item) }
                extra.append(try unit(item, base: key, in: syntax))

            default:
                ownershipPlace = ownershipPlace ?? item
                collapses = true
            }
        }

        guard let key else {
            throw syntax.fail("An entity needs use alias (<class[.family].alias>).", at: node.children.last!)
        }

        let ownership: OwnershipTimeline? = try ownershipPlace.map { place in
            guard let start = ownershipStart else {
                throw syntax.fail("There is no ownership block to start from.", at: place)
            }
            do throws(OwnershipTimeline.Error) {
                return try OwnershipTimeline(start: start, changes: ownershipChanges ?? [], collapses: collapses)
            } catch {
                throw syntax.fail(error.message(timeZone: timeZone), at: place)
            }
        }

        return [
            EntityDef(
                key: key,
                displayName: displayName,
                details: details,
                metadata: metadata,
                depreciation: depreciation,
                ownership: ownership,
                location: syntax.position(node)
            )
        ] + extra
    }

    // MARK: Ownership

    private func ownershipState(_ node: Node, details: String?, in syntax: ECSyntax) throws -> OwnershipState {
        guard let dateNode = node.child("ownership_date")?.child("date_value"),
              let share = node.child("ownership_share")?.field("value") else {
            throw syntax.fail("Ownership needs an effective_date and a percentage.", at: node)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let date = calendar.startOfDay(for: try ECValues.date(dateNode, timeZone: timeZone, in: syntax))
        return OwnershipState(date: date, share: try ECValues.percentage(share, in: syntax), details: details)
    }

    private func change(_ node: Node, in syntax: ECSyntax) throws -> OwnershipChange {
        var details: String?
        var divisions: [OwnershipDivision] = []

        for part in node.children {
            if part.name == "free_text" {
                let (keyword, text) = ECValues.freeText(part)
                guard keyword == "details" || keyword == "reason" else {
                    throw syntax.fail("Expected effective_date, percentage, details, reason or divide.", at: part)
                }
                details = text
            } else if part.name == "divide" {
                divisions = try part.all("division").map { try division($0, in: syntax) }
            }
        }
        return OwnershipChange(state: try ownershipState(node, details: details, in: syntax), divisions: divisions)
    }

    private func division(_ node: Node, in syntax: ECSyntax) throws -> OwnershipDivision {
        let share = try ECValues.percentage(node.field("value")!, in: syntax)
        if let ref = node.child("entity_ref") {
            return OwnershipDivision(owner: try ECValues.entity(ref, in: syntax), share: share)
        }
        let segments = node.child("divide_path")?.fields("segment").compactMap(\.text) ?? []
        guard segments.first == "owner" else {
            throw syntax.fail("Expected to(...) = <number> or owner.path(<number>).", at: node)
        }
        let owner: EntityRef
        switch segments.count {
        case 1: owner = .init(class: nil, family: nil, alias: try EntityAlias.parse(segments[0]))
        case 2: owner = .init(class: segments[0], family: nil, alias: try EntityAlias.parse(segments[1]))
        case 3: owner = .init(class: segments[0], family: segments[1], alias: try EntityAlias.parse(segments[2]))
        default: throw syntax.fail("An entity path has one to three parts.", at: node)
        }
        return OwnershipDivision(owner: owner, share: share)
    }

    // MARK: Depreciation

    private func depreciation(_ node: Node, in syntax: ECSyntax) throws -> DepreciationDeclaration {
        var method = false
        var life: UsefulLife?
        var residual: DepreciationResidual = .percentage(.zero)
        var account: AccountRef?
        var contra: AccountRef?

        for part in node.children {
            switch part.field ?? part.name {
            case "method":
                guard ["straight_line", "sl"].contains(part.text ?? "") else {
                    throw syntax.fail("Expected straight_line, the only method that is calculated, but found '\(part.text ?? "")'.", at: part)
                }
                method = true
            case "life":
                let years = try ECValues.decimal(part, in: syntax)
                guard let parsed = try? UsefulLife(years) else {
                    throw syntax.fail("A useful life of \(years) years isn't possible.", at: part)
                }
                life = parsed
            case "residual":
                residual = try self.residual(part, in: syntax)
            case "account":
                account = try ECValues.account(part, inParentheses: false, in: syntax)
            case "contra":
                contra = try ECValues.account(part, inParentheses: false, in: syntax)
            case "rollforward":
                throw syntax.fail("A later investment or revision of an asset (rollforward) isn't calculated yet.", at: part)
            default:
                continue
            }
        }

        guard method else { throw syntax.fail("A depreciation block needs a method.", at: node) }
        guard let life else { throw syntax.fail("A depreciation block needs a useful_life.", at: node) }
        guard let account else { throw syntax.fail("A depreciation block needs an account.", at: node) }
        guard let contra else { throw syntax.fail("A depreciation block needs a contra account.", at: node) }
        return DepreciationDeclaration(life: life, residual: residual, account: account, contra: contra)
    }

    private func residual(_ node: Node, in syntax: ECSyntax) throws -> DepreciationResidual {
        let name = node.field("name")?.text ?? ""
        let values = node.fields("value")
        let units = node.fields("unit")
        guard values.count == 1 else {
            throw syntax.fail(values.isEmpty ? "Expected a percentage or amount in residual_value." : "Expected one percentage or amount.", at: node)
        }
        let isPercentage = units.first.map { ["percent", "percentage"].contains($0.text ?? "") }
            ?? name.hasPrefix("residual_percent")
        return isPercentage
            ? .percentage(try ECValues.percentage(values[0], in: syntax))
            : .amount(try ECValues.money(values[0], in: syntax))
    }

    // MARK: Variants and units

    private func run(_ node: Node?) -> String? {
        node.map { node in
            node.children.compactMap { child -> String? in
                guard child.text != "(", child.text != ")" else { return nil }
                return child.name == "number" ? ECValues.printed(child.text ?? "") : child.text
            }.joined()
        }
    }

    private func nested(
        _ node: Node,
        parent: EntityKey,
        child: String?,
        in syntax: ECSyntax,
        build: (String?, String?, [String: String], EntityKey?) throws -> ([EntityDef], EntityDef?)
    ) throws -> [EntityDef] {
        // Only `variant <alias> {`; `use alias` inside is read below.
        var name = node.children.count > 1 && node.children[1].name == "alias_run" ? run(node.children[1]) : nil
        var display: String?
        var details: String?
        var metadata: [String: String] = [:]
        var children: [EntityDef] = []

        func key() throws -> EntityKey? {
            try name.map { try EntityKey(class: parent.class, family: parent.family, alias: parent.alias.appendingVariant($0)) }
        }

        for (index, part) in node.children.enumerated() {
            switch part.name {
            case "alias_run" where index > 0 && node.children[index - 1].text == "alias":
                guard name == nil else { throw syntax.fail("This already has an alias.", at: part) }
                name = run(part)
            case "metadata":
                metadata = try ECMetadata.read(part, in: syntax)
            case "free_text":
                let (keyword, text) = ECValues.freeText(part)
                switch keyword {
                case "display": display = text
                case "details": details = text
                default: throw syntax.fail("Expected use alias, metadata or details, but found '\(keyword)'.", at: part)
                }
            case "subvariant", "trait":
                guard let parentKey = try key() else {
                    throw syntax.fail("Write the alias before a \(part.name).", at: part)
                }
                children += try part.name == "subvariant"
                    ? subvariant(part, parent: parentKey, in: syntax)
                    : trait(part, parent: parentKey, in: syntax)
            default:
                continue
            }
        }

        let (prefix, own) = try build(display, details, metadata, try key())
        return prefix + children + (own.map { [$0] } ?? [])
    }

    private func variant(_ node: Node, base: EntityKey, in syntax: ECSyntax) throws -> [EntityDef] {
        try nested(node, parent: base, child: nil, in: syntax) { display, details, metadata, key in
            ([], key.map { EntityDef(key: $0, displayName: display, details: details, metadata: metadata) })
        }
    }

    /// A subvariant or trait shows its details as its name, as before.
    private func subvariant(_ node: Node, parent: EntityKey, in syntax: ECSyntax) throws -> [EntityDef] {
        try nested(node, parent: parent, child: nil, in: syntax) { display, details, metadata, key in
            ([], key.map { EntityDef(key: $0, displayName: details, metadata: metadata) })
        }
    }

    private func trait(_ node: Node, parent: EntityKey, in syntax: ECSyntax) throws -> [EntityDef] {
        try subvariant(node, parent: parent, in: syntax)
    }

    private func unit(_ node: Node, base: EntityKey, in syntax: ECSyntax) throws -> EntityDef {
        var owner: String?
        var alias: String?
        var display: String?
        var details: String?
        var metadata: [String: String] = [:]
        var profile: EntityUnitProfile?
        var depreciation: DepreciationDeclaration?
        var kia: KIAShares?
        var exclusion: String?

        for (index, part) in node.children.enumerated() {
            let previous = index > 0 ? node.children[index - 1].text : nil
            switch part.name {
            case "alias_run" where part.field == "owner":
                owner = run(part)
            case "alias_run":
                guard alias == nil || previous != "alias" else {
                    throw syntax.fail("Expected metadata, details or depreciation; the unit already has an alias.", at: part)
                }
                alias = run(part)
            case "free_text":
                let (keyword, text) = ECValues.freeText(part)
                switch keyword {
                case "display": display = text
                case "details": details = text
                default: throw syntax.fail("Expected use alias, of, metadata, profile, details or depreciation, but found '\(keyword)'.", at: part)
                }
            case "metadata":
                metadata = try ECMetadata.read(part, in: syntax)
            case "profile":
                profile = try self.profile(part, in: syntax)
            case "depreciation":
                depreciation = try self.depreciation(part, in: syntax)
            case "kia":
                (kia, exclusion) = try self.kia(part, in: syntax)
            default:
                continue
            }
        }

        guard let alias else { throw syntax.fail("Expected unit { use alias … } or unit <alias> { … }.", at: node) }

        func merged(_ base: EntityAlias, with child: EntityAlias) throws -> EntityAlias {
            var out = try base.appendingVariant(child.name)
            for variant in child.variant ?? [] {
                out = try out.appendingVariant(variant)
            }
            return out
        }

        let child = try EntityAlias.parse(alias)
        let combined = try owner.map { try merged(base.alias.appendingVariant($0), with: child) } ?? merged(base.alias, with: child)
        if let details { metadata["details"] = details }

        return EntityDef(
            key: try EntityKey(class: base.class, family: base.family, alias: combined),
            displayName: display,
            metadata: metadata,
            profile: profile,
            kia: kia,
            kiaExclusion: exclusion
        ).with { $0.depreciation = depreciation }
    }

    // MARK: Profile and KIA

    private func profile(_ node: Node, in syntax: ECSyntax) throws -> EntityUnitProfile {
        var acquisition: AssetAcquisitionProfile?
        var commission: Date?
        var disposal: AssetDisposalProfile?
        var legacyDate: Date?
        var legacyCost: AssetAcquisitionCost?

        for (index, part) in node.children.enumerated() {
            switch part.name {
            case "acquisition":
                let parsed = try self.acquisition(part, in: syntax)
                if var known = acquisition {
                    known.date = known.date ?? parsed.date
                    known.entry = known.entry ?? parsed.entry
                    known.account = known.account ?? parsed.account
                    known.valuation = known.valuation ?? parsed.valuation
                    acquisition = known
                } else {
                    acquisition = parsed
                }
            case "disposal":
                guard disposal == nil else { throw syntax.fail("An asset has one disposal.", at: part) }
                disposal = try self.disposal(part, in: syntax)
            case "date_block":
                let date = try ECValues.date(Node(name: "date_value", children: [part], range: part.range), timeZone: timeZone, in: syntax)
                if node.children[index - 1].text == "commission_date" { commission = date } else { legacyDate = date }
            case "valuation":
                legacyCost = try valuation(part, in: syntax)
            default:
                continue
            }
        }

        if var known = acquisition {
            known.date = known.date ?? legacyDate
            known.valuation = known.valuation ?? legacyCost
            acquisition = known
        } else {
            acquisition = AssetAcquisitionProfile(date: legacyDate, valuation: legacyCost)
        }
        if let found = acquisition, found.date == nil, found.entry == nil, found.account == nil, found.valuation == nil {
            acquisition = nil
        }
        return EntityUnitProfile(acquisition: acquisition, commissionDate: commission, disposal: disposal)
    }

    private func disposal(_ node: Node, in syntax: ECSyntax) throws -> AssetDisposalProfile {
        var date: Date?
        var entry: Int?
        var account: AccountRef?
        var contra: AccountRef?
        var result: AccountRef?

        for part in node.children {
            switch part.field ?? part.name {
            case "date_block":
                date = try ECValues.date(Node(name: "date_value", children: [part], range: part.range), timeZone: timeZone, in: syntax)
            case "entry":
                entry = try ECValues.integer(part, in: syntax)
            case "account":
                account = try ECValues.account(part, inParentheses: false, in: syntax)
            case "contra":
                contra = try ECValues.account(part, inParentheses: false, in: syntax)
            case "result":
                result = try ECValues.account(part, inParentheses: false, in: syntax)
            default:
                continue
            }
        }

        guard let date else { throw syntax.fail("A disposal needs a date.", at: node) }
        guard let entry else { throw syntax.fail("A disposal needs the entry that books it.", at: node) }
        guard let account else { throw syntax.fail("A disposal needs an account.", at: node) }
        guard let contra else { throw syntax.fail("A disposal needs a contra account.", at: node) }
        guard let result else { throw syntax.fail("A disposal needs a result account.", at: node) }
        return AssetDisposalProfile(date: date, entry: entry, account: account, contra: contra, result: result)
    }

    private func acquisition(_ node: Node, in syntax: ECSyntax) throws -> AssetAcquisitionProfile {
        var profile = AssetAcquisitionProfile()
        for part in node.children {
            switch part.field ?? part.name {
            case "date_block":
                profile.date = try ECValues.date(Node(name: "date_value", children: [part], range: part.range), timeZone: timeZone, in: syntax)
            case "entry":
                profile.entry = try ECValues.integer(part, in: syntax)
            case "account_ref":
                profile.account = try ECValues.account(part, inParentheses: false, in: syntax)
            case "valuation":
                profile.valuation = try valuation(part, in: syntax)
            default:
                continue
            }
        }
        return profile
    }

    private func valuation(_ node: Node, in syntax: ECSyntax) throws -> AssetAcquisitionCost {
        guard let cost = node.all("cost").last else {
            throw syntax.fail("Expected valuation.acquisition_cost.", at: node)
        }
        var direct: Money?
        var indirect: Money = .zero
        for (part, value) in zip(cost.fields("part"), cost.fields("value")) {
            if part.text == "direct" { direct = try ECValues.money(value, in: syntax) } else { indirect = try ECValues.money(value, in: syntax) }
        }
        guard let direct else { throw syntax.fail("Expected direct.", at: cost) }
        return AssetAcquisitionCost(direct: direct, indirect: indirect)
    }

    private func kia(_ node: Node, in syntax: ECSyntax) throws -> (KIAShares?, String?) {
        var shares: KIAShares?
        var exclusion: String?

        for part in node.children {
            if part.name == "shares" {
                let kinds = part.all("share_kind")
                guard kinds.count == 1, let kind = kinds.first else {
                    throw syntax.fail("Expected exactly one of percentage or amount.", at: part)
                }
                let owners = try kind.all("entity_ref").map { try ECValues.entity($0, in: syntax) }
                let values = kind.fields("value")
                let declared: KIAShares.Raw = kind.field("kind")?.text == "percentage"
                    ? .percentages(try zip(owners, values).map { .init(owner: $0, value: try ECValues.percentage($1, in: syntax)) })
                    : .amounts(try zip(owners, values).map { .init(owner: $0, value: try ECValues.money($1, in: syntax)) })
                do throws(KIAShares.Error) {
                    shares = try KIAShares(declared)
                } catch {
                    throw syntax.fail(error.errorDescription ?? "\(error)", at: part)
                }
            } else if part.field == "excluded" {
                exclusion = ECValues.words(part)
            }
        }

        guard shares != nil || exclusion != nil else {
            throw syntax.fail("Expected kia shares or excluded block.", at: node)
        }
        return (shares, exclusion)
    }
}

private extension EntityDef {
    func with(_ change: (inout EntityDef) -> Void) -> EntityDef {
        var copy = self
        change(&copy)
        return copy
    }
}
