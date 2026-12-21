import Foundation
import Accounting
import Position

public extension EntryCompilerParsing {
    /// The share an owner starts with, after the word `ownership`:
    ///
    ///     ownership { effective_date = 2023-01-01  percentage = 50 }
    @inlinable
    func parseOwnershipStart(
        tz: TimeZone
    ) throws -> OwnershipState {
        advance()
        try beginBlock()

        var date: Date?
        var share: Percentage?

        while current != .rBrace && current != .eof {
            switch current {
            case .ident("effective_date"), .keyword("effective_date"),
                 .ident("date"), .keyword("date"):
                date = try parseOwnershipDate(tz: tz)

            case .ident("percentage"), .keyword("percentage"):
                advance()
                if current == .equals { advance() }
                share = try expectPercentage()

            default:
                throw ParserError.unexpectedToken(current, expected: "effective_date or percentage", at: loc())
            }
        }

        guard let date, let share else {
            throw ParserError.unexpectedToken(current, expected: "effective_date and percentage in ownership", at: loc())
        }

        try endBlock()
        return OwnershipState(date: date, share: share)
    }

    /// The later changes, after the word `rollforward`:
    ///
    ///     rollforward {
    ///         change {
    ///             effective_date = 2024-01-01
    ///             percentage = 20
    ///             details { Joined }
    ///             divide { to(owner.one) = 50  to(owner.two) = 50 }
    ///         }
    ///     }
    @inlinable
    func parseOwnershipChanges(
        tz: TimeZone
    ) throws -> [OwnershipChange] {
        advance()
        try expect(.lBrace)

        var changes: [OwnershipChange] = []

        while current != .rBrace && current != .eof {
            guard current == .keyword("change") || current == .ident("change") else {
                throw ParserError.unexpectedToken(current, expected: "change", at: loc())
            }

            advance()
            try expect(.lBrace)

            var date: Date?
            var share: Percentage?
            var details: String?
            var divisions: [OwnershipDivision] = []

            while current != .rBrace && current != .eof {
                switch current {
                case .keyword("effective_date"), .ident("effective_date"),
                     .keyword("date"), .ident("date"):
                    date = try parseOwnershipDate(tz: tz)

                case .keyword("percentage"), .ident("percentage"):
                    advance()
                    if current == .equals { advance() }
                    share = try expectPercentage()

                case .keyword("details"), .ident("details"),
                     .keyword("reason"), .ident("reason"):
                    details = try parseFreeTextBlock(named: "details")

                case .keyword("divide"), .ident("divide"):
                    divisions = try parseOwnershipDivideBlock()

                default:
                    throw ParserError.unexpectedToken(
                        current,
                        expected: "effective_date/date/percentage/details/reason/divide or '}'",
                        at: loc()
                    )
                }
            }

            guard let date, let share else {
                throw ParserError.unexpectedToken(current, expected: "effective_date and percentage in change", at: loc())
            }

            try expect(.rBrace)

            changes.append(
                OwnershipChange(
                    state: OwnershipState(date: date, share: share, details: details),
                    divisions: divisions
                )
            )
        }

        try expect(.rBrace)
        return changes
    }

    /// An ownership starts with the day itself, whatever time was written.
    @inlinable
    func parseOwnershipDate(
        tz: TimeZone
    ) throws -> Date {
        let (_, spec) = try parseNamedDateOrInferExpecting(
            names: ["effective_date", "date"],
            tz: tz,
            allowInfer: false
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        return calendar.startOfDay(for: try spec.asAbsolute(loc: loc()))
    }

    @inlinable
    func parseOwnershipDivideBlock() throws -> [OwnershipDivision] {
        switch current {
        case .keyword("divide"), .ident("divide"):
            advance()
        default:
            throw ParserError.unexpectedToken(
                current,
                expected: "divide",
                at: loc()
            )
        }

        try expect(.lBrace)

        var out: [OwnershipDivision] = []

        while current != .rBrace && current != .eof {
            switch current {
            case .keyword("to"), .ident("to"),
                 .keyword("owner"), .ident("owner"):
                out.append(
                    try parseOwnershipDivideEntry()
                )

            default:
                throw ParserError.unexpectedToken(
                    current,
                    expected: "to(...) = <number> or owner.path(<number>)",
                    at: loc()
                )
            }
        }

        try expect(.rBrace)
        return out
    }

    @inlinable
    func parseOwnershipDivideEntry() throws -> OwnershipDivision {
        switch current {
        case .keyword("to"), .ident("to"):
            advance()
            try expect(.lPar)

            let owner = try parseEntityRefFlexible()

            try expect(.rPar)
            try expect(.equals)

            let share = try expectPercentage()

            return OwnershipDivision(owner: owner, share: share)

        default:
            let owner = try parseOwnershipDivideTargetRef()

            try expect(.lPar)
            let share = try expectPercentage()
            try expect(.rPar)

            return OwnershipDivision(owner: owner, share: share)
        }
    }

    @inlinable
    func parseOwnershipDivideTargetRef() throws -> EntityRef {
        var segs: [String] = []

        while true {
            let segment: String

            switch current {
            case let .ident(s), let .entity(s), let .account(s):
                segment = s
                advance()

            case let .keyword(s):
                segment = s
                advance()

            default:
                throw ParserError.unexpectedToken(
                    current,
                    expected: "entity path",
                    at: loc()
                )
            }

            segs.append(segment)

            if current == .dot || current == .arrow {
                advance()
                continue
            }

            break
        }

        return try makeEntityRef(from: segs)
    }
}
