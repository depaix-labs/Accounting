import Accounting
import Foundation

public extension RGSPrinter {
    static func vatOverview(
        _ title: String = "BTW / Taxes Overview",
        bundle: StatementBundle,
        chart: CompiledChart,
        includeCorrections: Bool = true,
        minAbs: Decimal = 0
    ) throws {
        let overview = try RGSAssembler.vatOverview(
            title,
            bundle: bundle,
            chart: chart,
            includeCorrections: includeCorrections,
            minAbs: minAbs
        )

        let labelCol = 60
        let codeCol = 25
        let gapSpace = 2
        let gap = String(repeating: " ", count: gapSpace)
        let labelWidth = labelCol - gapSpace

        @inline(__always)
        func wrapLabel(
            _ text: String,
            indent: Int,
            width: Int
        ) -> [String] {
            let prefix = String(
                repeating: " ",
                count: indent
            )

            var words = text
                .split(
                    separator: " ",
                    omittingEmptySubsequences: false
                )
                .map(String.init)

            var lines: [String] = []
            var line = ""

            func flush() {
                lines.append(
                    prefix + line.trimmingCharacters(
                        in: .whitespaces
                    )
                )
                line = ""
            }

            while !words.isEmpty {
                let word = words.removeFirst()
                let candidate = line.isEmpty
                    ? word
                    : line + " " + word

                if prefix.count + candidate.count <= width {
                    line = candidate
                    continue
                }

                if !line.isEmpty {
                    flush()

                    if prefix.count + word.count <= width {
                        line = word
                    } else {
                        var index = word.startIndex
                        while index < word.endIndex {
                            let next = word.index(
                                index,
                                offsetBy: max(1, width - prefix.count),
                                limitedBy: word.endIndex
                            ) ?? word.endIndex

                            lines.append(
                                prefix + String(word[index..<next])
                            )

                            index = next
                        }
                    }

                    continue
                }

                var index = word.startIndex
                while index < word.endIndex {
                    let next = word.index(
                        index,
                        offsetBy: max(1, width - prefix.count),
                        limitedBy: word.endIndex
                    ) ?? word.endIndex

                    lines.append(
                        prefix + String(word[index..<next])
                    )

                    index = next
                }
            }

            if !line.isEmpty {
                flush()
            }

            if lines.isEmpty {
                lines = [prefix]
            }

            return lines
        }

        func printSection(
            _ section: VATOverview.Section
        ) {
            guard !section.rows.isEmpty else {
                return
            }

            printHeader(section.title)
            print(
                pad("Label", labelWidth)
                    + gap
                    + pad("Code", codeCol)
                    + "Amount"
            )

            let baseLevel = section.rows
                .map(\.level)
                .min() ?? 0

            for row in section.rows {
                let indentSpaces = max(
                    0,
                    (row.level - baseLevel) * 2
                )

                let wrapped = wrapLabel(
                    row.label,
                    indent: indentSpaces,
                    width: labelWidth
                )

                if let first = wrapped.first {
                    print(
                        pad(first, labelWidth)
                            + gap
                            + pad(row.code, codeCol)
                            + fmtDec(row.amount)
                    )
                }

                for continuation in wrapped.dropFirst() {
                    print(
                        pad(continuation, labelWidth)
                    )
                }
            }
        }

        var printedAnySection = false

        for section in overview.sections {
            if printedAnySection {
                print("")
            }

            printSection(section)
            printedAnySection = true
        }

        if !overview.summaries.isEmpty || overview.netPosition != nil {
            if printedAnySection {
                print("")
            }

            printHeader("Samenvatting")
            print(
                pad("Label", labelWidth)
                    + gap
                    + pad("Code", codeCol)
                    + "Amount"
            )

            for summary in overview.summaries {
                print(
                    pad(summary.label, labelWidth)
                        + gap
                        + pad(summary.code ?? "—", codeCol)
                        + fmtDec(summary.amount)
                )
            }

            if let netPosition = overview.netPosition {
                print(
                    pad(
                        "Netto BTW-positie (te betalen − te vorderen)",
                        labelWidth
                    )
                        + gap
                        + pad("—", codeCol)
                        + fmtDec(netPosition)
                )
            }
        }
    }
}
