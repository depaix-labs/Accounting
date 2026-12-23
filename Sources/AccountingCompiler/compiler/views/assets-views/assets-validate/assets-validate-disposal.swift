import Accounting
import Foundation

/// A disposal as it is calculated and as its entry books it.
public struct AssetDisposalValidation: Sendable, Equatable {
    public let date: Date
    public let entry: Int
    /// Calculated: the depreciation up to the month of the disposal.
    public let accumulatedDepreciation: Decimal
    /// Calculated: the cost less that depreciation.
    public let bookValue: Decimal
    /// Booked: the price without VAT.
    public let proceeds: Decimal
    /// Booked: a gain is positive, a loss negative.
    public let result: Decimal
}

extension AssetViews {
    enum AssetDisposalCheck {
        static func run(
            key: EntityKey,
            disposal: AssetDisposal?,
            cost: Decimal?,
            depreciation: DepreciationConfig?,
            entries: [LinkedEntry],
            calendar: Calendar,
            tolerance: Decimal
        ) -> (AssetDisposalValidation?, [AssetAcquisitionValidationIssue]) {
            var issues: [AssetAcquisitionValidationIssue] = []

            func fail(_ message: String) {
                issues.append(.init(severity: .error, message: message))
            }

            for entry in entries where entry.id != disposal?.entry {
                guard entry.lines.contains(where: { $0.entity == key && booksDisposal($0.account.code) }) else {
                    continue
                }

                let name = entry.id.map(String.init) ?? "without an id"
                fail(
                    disposal.map { "entry \(name) books a disposal, but the profile links entry \($0.entry)" }
                        ?? "entry \(name) books a disposal, but the profile has none"
                )
            }

            guard let disposal else {
                return (nil, issues)
            }

            guard let entry = entries.first(where: { $0.id == disposal.entry }) else {
                fail("disposal entry \(disposal.entry) doesn't exist")
                return (nil, issues)
            }

            guard let cost else {
                fail("a disposal needs the acquisition cost")
                return (nil, issues)
            }

            let lines = entry.lines.filter { $0.entity == key }

            /// Debit is positive.
            func booked(_ account: AccountKey) -> Decimal {
                net(lines.filter { $0.account == account })
            }

            let accumulated = depreciation?.accumulatedAtDisposal(calendar: calendar) ?? 0
            let bookValue = cost - accumulated
            let removedCost = -booked(disposal.account)
            let removedDepreciation = booked(disposal.contra)
            let result = -booked(disposal.result)

            if !calendar.isDate(entry.date, inSameDayAs: disposal.date) {
                fail("disposal entry \(disposal.entry) has another date than the disposal")
            }

            if (removedCost - cost).magnitude > tolerance {
                fail("disposal entry \(disposal.entry) removes a cost of \(removedCost), not \(cost)")
            }

            if (removedDepreciation - accumulated).magnitude > tolerance {
                fail("disposal entry \(disposal.entry) removes a depreciation of \(removedDepreciation), not \(accumulated)")
            }

            // The rest of a balanced entry is the price, so the result is right once it is all on its account.
            for line in lines where line.account.code.hasPrefix("W")
                && line.account != disposal.result
                && line.account != depreciation?.account {
                fail("disposal entry \(disposal.entry) books a result on \(line.account.code), not on \(disposal.result.code)")
            }

            // Whatever was forgotten or booked too late, stays behind on the balance sheet.
            let left = net(
                entries.flatMap(\.lines).filter {
                    $0.entity == key && isFixedAsset($0.account.code)
                }
            )
            if left.magnitude > tolerance {
                fail("\(left) is left on the balance sheet after the disposal")
            }

            return (
                AssetDisposalValidation(
                    date: disposal.date,
                    entry: disposal.entry,
                    accumulatedDepreciation: accumulated,
                    bookValue: bookValue,
                    proceeds: removedCost - removedDepreciation + result,
                    result: result
                ),
                issues
            )
        }

        private static func net(
            _ lines: [LinkedLine]
        ) -> Decimal {
            lines.reduce(0) {
                $0 + ($1.direction == .debit ? $1.amount.value : -$1.amount.value)
            }
        }

        private static func isFixedAsset(
            _ code: String
        ) -> Bool {
            code.hasPrefix("BMva") || code.hasPrefix("BIva")
        }

        /// The accounts that RGS has only for disposals.
        private static func booksDisposal(
            _ code: String
        ) -> Bool {
            if isFixedAsset(code) {
                return ["VvpDes", "AkpDes", "CaeDca"].contains { code.hasSuffix($0) }
            }

            return code.hasPrefix("WAfsRvm") || code.hasPrefix("WAfsRvi")
        }
    }
}
