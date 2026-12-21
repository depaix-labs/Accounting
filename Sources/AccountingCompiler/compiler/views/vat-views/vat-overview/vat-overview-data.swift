import Accounting
import Foundation

private struct VATSectionSpec: Sendable {
    let title: String
    let rootCodes: [String]
    let prefixes: [String]
}

public extension RGSAssembler {
    static func vatOverview(
        _ title: String = "BTW / Taxes Overview",
        bundle: StatementBundle,
        chart: CompiledChart,
        includeCorrections: Bool = true,
        minAbs: Decimal = 0
    ) throws -> VATOverview {
        let maps = try RGSAssembler.makeMaps(
            from: chart
        )

        let nodes = chart.nodes

        let idByCode: [String: Int] = Dictionary(
            uniqueKeysWithValues: nodes.map {
                ($0.codes.code, $0.id)
            }
        )

        let codeById: [Int: String] = Dictionary(
            uniqueKeysWithValues: nodes.map {
                ($0.id, $0.codes.code)
            }
        )

        let labelById: [Int: String] = Dictionary(
            uniqueKeysWithValues: nodes.map {
                ($0.id, $0.labels.short)
            }
        )

        let levelById: [Int: Int] = Dictionary(
            uniqueKeysWithValues: nodes.map {
                ($0.id, Int($0.level))
            }
        )

        let dirById = maps.directionById
        let parentById = maps.parentById
        let totals = bundle.totalsById

        @inline(__always)
        func shownAmount(
            for id: Int
        ) -> Decimal {
            let raw = totals[id] ?? 0
            let direction = dirById[id] ?? .debit

            return RGSAssembler.present(
                raw,
                direction: direction,
                mode: .apply
            )
        }

        @inline(__always)
        func absAmount(
            for id: Int
        ) -> Decimal {
            let amount = shownAmount(for: id)
            return amount < 0 ? -amount : amount
        }

        @inline(__always)
        func makeRow(
            for id: Int
        ) -> VATOverview.Row {
            VATOverview.Row(
                id: id,
                level: levelById[id] ?? 0,
                label: labelById[id] ?? codeById[id] ?? "#\(id)",
                code: codeById[id] ?? "",
                amount: shownAmount(for: id)
            )
        }

        @inline(__always)
        func sortKey(
            for id: Int
        ) -> String {
            maps.sortKeyById[id]
                ?? codeById[id]
                ?? "\(id)"
        }

        func buildSection(
            _ spec: VATSectionSpec
        ) -> VATOverview.Section? {
            let matchedIds: Set<Int> = Set(
                nodes.compactMap { node -> Int? in
                    let code = node.codes.code

                    guard spec.prefixes.contains(where: {
                        code.hasPrefix($0)
                    }) else {
                        return nil
                    }

                    return node.id
                }
            )

            guard !matchedIds.isEmpty else {
                return nil
            }

            let visibleIds: Set<Int> = {
                if minAbs > 0 {
                    return Set(
                        matchedIds.filter { id in
                            absAmount(for: id) >= minAbs
                        }
                    )
                }

                return matchedIds
            }()

            guard !visibleIds.isEmpty else {
                return nil
            }

            let rootIds: Set<Int> = Set(
                spec.rootCodes.compactMap { code in
                    idByCode[code]
                }
            )

            var keptIds = rootIds

            for id in visibleIds {
                keptIds.insert(id)

                var current = id
                while let parent = parentById[current],
                      matchedIds.contains(parent) {
                    keptIds.insert(parent)
                    current = parent
                }
            }

            let rows = keptIds
                .sorted { lhs, rhs in
                    let left = sortKey(for: lhs)
                    let right = sortKey(for: rhs)

                    if left == right {
                        return lhs < rhs
                    }

                    return left < right
                }
                .map(makeRow)

            guard !rows.isEmpty else {
                return nil
            }

            return VATOverview.Section(
                title: spec.title,
                rows: rows
            )
        }

        let sectionSpecs: [VATSectionSpec] = [
            .init(
                title: title,
                rootCodes: [
                    "BSchBep",
                    "BSchBepBtw",
                    "BSchBepEob",
                    "BSchBepBaf",
                ],
                prefixes: [
                    "BSchBepBtw",
                    "BSchBepEob",
                    "BSchBepBaf",
                    "BSchBepBla",
                    "BSchBepBlv",
                    "BSchBepBlo",
                    "BSchBepBop",
                    "BSchBepBlw",
                    "BSchBepBlb",
                    "BSchBepBlu",
                    "BSchBepBoo",
                ]
            ),
            .init(
                title: "Vorderingen uit hoofde van belastingen",
                rootCodes: [
                    "BVorVbk",
                ],
                prefixes: [
                    "BVorVbk",
                ]
            ),
        ]

        var sections = sectionSpecs.compactMap(
            buildSection
        )

        if includeCorrections,
           let corrections = buildSection(
                .init(
                    title: "Correcties (privégebruik) — winst & verlies",
                    rootCodes: [
                        "WBedTraBot",
                        "WBedAutBop",
                    ],
                    prefixes: [
                        "WBedTraBot",
                        "WBedAutBop",
                    ]
                )
           ) {
            sections.append(corrections)
        }

        var summaries: [VATOverview.Summary] = []

        if let btwId = idByCode["BSchBepBtw"] {
            summaries.append(
                .init(
                    label: "Saldo BTW op balans (te betalen)",
                    code: "BSchBepBtw",
                    amount: shownAmount(for: btwId)
                )
            )
        }

        if let euPayableId = idByCode["BSchBepEob"] {
            summaries.append(
                .init(
                    label: "Te betalen EU OB",
                    code: "BSchBepEob",
                    amount: shownAmount(for: euPayableId)
                )
            )
        }

        if let receivableId = idByCode["BVorVbkTvo"] {
            summaries.append(
                .init(
                    label: "Te vorderen BTW",
                    code: "BVorVbkTvo",
                    amount: shownAmount(for: receivableId)
                )
            )
        }

        if let euReceivableId = idByCode["BVorVbkEob"] {
            summaries.append(
                .init(
                    label: "Te vorderen EU OB",
                    code: "BVorVbkEob",
                    amount: shownAmount(for: euReceivableId)
                )
            )
        }

        let netPosition: Decimal? = {
            guard
                let payableId = idByCode["BSchBepBtw"],
                let receivableId = idByCode["BVorVbkTvo"]
            else {
                return nil
            }

            return shownAmount(for: payableId)
                - shownAmount(for: receivableId)
        }()

        return .init(
            title: title,
            sections: sections,
            summaries: summaries,
            netPosition: netPosition
        )
    }
}
