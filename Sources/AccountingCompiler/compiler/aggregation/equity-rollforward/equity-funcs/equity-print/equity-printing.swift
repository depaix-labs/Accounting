import Accounting
import Foundation

public func printHeader(
    _ title: String
) {
    print("\n\(title)")
    print(String(repeating: "—", count: title.count))
}

public func printPeriod(
    label: String,
    rows: PeriodRollforward,
    entities: EntityStore,
    cfg: EquityRollforwardConfig
) {
    let d = cfg.fractionDigits
    let ownerWidth = 34

    let table: EquityOwnerDisplayTable

    do {
        table = try makeEquityOwnerDisplayTable(
            rows: rows,
            entities: entities,
            cfg: cfg
        )
    } catch {
        print("\n\(label)")
        print("error: \(error)")
        return
    }

    func printableRowLabel(
        _ row: EquityOwnerDisplayRow
    ) -> String {
        let baseLabel: String

        if row.label.hasPrefix("  ") {
            baseLabel = "↳ " + String(row.label.dropFirst(2))
        } else {
            baseLabel = row.label
        }

        let exclusionSuffix = row.includeInSum
            ? ""
            : " [excluded]"

        if row.style == .subtotal {
            return "[subtotal] \(baseLabel)\(exclusionSuffix)"
        }

        return "\(baseLabel)\(exclusionSuffix)"
    }

    func printTableHeader() {
        print(
            "\(pad("Owner", ownerWidth)) " +
            "\(pad("Begin", 14, .right)) " +
            "\(pad("Stort", 14, .right)) " +
            "\(pad("Onttrek", 14, .right)) " +
            "\(pad("Winst", 14, .right)) " +
            "\(pad("Eind", 14, .right))"
        )
    }

    func printDisplayRow(
        _ row: EquityOwnerDisplayRow,
        digits d: Int
    ) {
        let name = printableRowLabel(row)

        print(
            "\(pad(name, ownerWidth)) " +
            "\(pad(fmtDec(row.begin, digits: d), 14, .right)) " +
            "\(pad(fmtDec(row.stort, digits: d), 14, .right)) " +
            "\(pad(fmtDec(row.onttrek, digits: d), 14, .right)) " +
            "\(pad(fmtDec(row.winst, digits: d), 14, .right)) " +
            "\(pad(fmtDec(row.end, digits: d), 14, .right))"
        )

        let detailLine = [
            row.detail,
            row.includeInSum ? nil : "Excluded from section total"
        ]
        .compactMap { value -> String? in
            guard let value, !value.isEmpty else {
                return nil
            }

            return value
        }
        .joined(separator: " • ")

        if !detailLine.isEmpty {
            print("    \(detailLine)")
        }
    }

    func printSectionFooter(
        _ section: EquityOwnerDisplaySectionTable
    ) {
        print(String(repeating: "-", count: ownerWidth + 1 + 14 * 5))
        print(
            "\(pad("TOTAAL", ownerWidth)) " +
            "\(pad(fmtDec(section.totalBegin, digits: d), 14, .right)) " +
            "\(pad(fmtDec(section.totalStort, digits: d), 14, .right)) " +
            "\(pad(fmtDec(section.totalOnttrek, digits: d), 14, .right)) " +
            "\(pad(fmtDec(section.totalWinst, digits: d), 14, .right)) " +
            "\(pad(fmtDec(section.totalEnd, digits: d), 14, .right))"
        )
    }

    print("\n\(label)")
    print("Winst source: \(rows.winstSource)")
    print("• Net income (total, injected): \(fmtDec(rows.niTotal, digits: d))")

    if rows.niTotal != 0 {
        let names = ownerNameMap(entities)
        let shares = rows.allocationNote
            .filter { $0.value.1 != 0 }
            .sorted { $0.key < $1.key }
            .map { "\(names[$0.key] ?? "owner#\($0.key)") \(fmtPct($0.value.0, digits: 2))" }

        print("• Shares of it, before reallocation: \(shares.joined(separator: ", "))")
    }

    for (sectionIndex, section) in table.sections.enumerated() {
        if sectionIndex > 0 {
            print("")
        }

        printTableHeader()

        for row in section.rows {
            printDisplayRow(
                row,
                digits: d
            )
        }

        printSectionFooter(section)
    }

    let identity = table.actualTotalBegin
        + table.actualTotalStort
        - table.actualTotalOnttrek
        + table.actualTotalWinst

    print("")
    print(
        "Werkelijk totaal (ruw) → " +
        "Begin: \(fmtDec(table.actualTotalBegin, digits: d)) | " +
        "Stort: \(fmtDec(table.actualTotalStort, digits: d)) | " +
        "Onttrek: \(fmtDec(table.actualTotalOnttrek, digits: d)) | " +
        "Winst: \(fmtDec(table.actualTotalWinst, digits: d)) | " +
        "Eind: \(fmtDec(table.actualTotalEnd, digits: d))"
    )

    print(
        "Check totals → Opening: \(fmtDec(rows.openingTotal, digits: d)) | " +
        "Closing: \(fmtDec(rows.closingTotal, digits: d))"
    )

    print(
        "Identity: Begin + Stort − Onttrekkingen + Winst = " +
        "\(fmtDec(identity, digits: d))"
    )
}
