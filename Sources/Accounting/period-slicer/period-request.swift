import Foundation

/// The period a report was asked for, read from what was typed: `2026Q2`, `2026-06-15`, or --from
/// and --to.
public struct PeriodRequest: Sendable {
    /// `custom` when a range was given.
    public let shape: PeriodShape
    public let anchor: Date
    public let customFrom: Date?
    public let customTo: Date?
    public let windows: PeriodWindows

    public init(
        shape requestedShape: PeriodShape,
        anchor rawAnchor: String?,
        from rawCustomFrom: String? = nil,
        to rawCustomTo: String? = nil,
        defaultAnchor: @autoclosure () -> Date = Date(),
        now: Date = Date(),
        timeZone: TimeZone
    ) throws {
        let calendar = periodCalendar(
            timeZone: timeZone
        )

        let trimmedAnchor = Self.normalizedPeriodInput(rawAnchor)
        let trimmedCustomFrom = Self.normalizedPeriodInput(rawCustomFrom)
        let trimmedCustomTo = Self.normalizedPeriodInput(rawCustomTo)

        let parsedCustomFrom = try trimmedCustomFrom.map {
            try PeriodAnchorParser.parseFullDate(
                $0,
                label: "--from",
                timeZone: timeZone,
                calendar: calendar
            )
        }

        let parsedCustomTo = try trimmedCustomTo.map {
            try PeriodAnchorParser.parseFullDate(
                $0,
                label: "--to",
                timeZone: timeZone,
                calendar: calendar
            )
        }

        if let parsedCustomFrom,
           let parsedCustomTo,
           parsedCustomFrom > parsedCustomTo {
            throw PeriodAnchorParseError.invalidCustomRange(
                from: localDateString(parsedCustomFrom, timeZone: timeZone),
                to: localDateString(parsedCustomTo, timeZone: timeZone)
            )
        }

        if requestedShape.kind == .custom,
           parsedCustomFrom == nil,
           parsedCustomTo == nil {
            throw PeriodAnchorParseError.missingCustomRange
        }

        let shape: PeriodShape = {
            guard parsedCustomFrom != nil || parsedCustomTo != nil else {
                return requestedShape
            }

            return .init(
                kind: .custom,
                rangeToDate: false
            )
        }()

        let resolvedAnchor: Date = try {
            if let trimmedAnchor {
                let parsed = try PeriodAnchorParser.parse(
                    trimmedAnchor,
                    kind: requestedShape.kind,
                    timeZone: timeZone,
                    calendar: calendar
                )

                let namesDay = try PeriodAnchorParser.parseFullDateIfPresent(
                    trimmedAnchor,
                    label: "--anchor",
                    timeZone: timeZone,
                    calendar: calendar
                ) != nil

                guard shape.rangeToDate, !namesDay else {
                    return parsed
                }

                // "2025" or "2026Q2" names a whole period, so its to-date range runs
                // through today, or through its end once it has passed.
                let whole = PeriodSlicer.resolve(
                    shape: .init(kind: shape.kind),
                    anchor: parsed,
                    calendar: calendar
                ).window

                return max(
                    parsed,
                    min(
                        now,
                        whole.to ?? now
                    )
                )
            }

            if let parsedCustomFrom {
                return parsedCustomFrom
            }

            if let parsedCustomTo {
                return parsedCustomTo
            }

            return defaultAnchor()
        }()

        self.shape = shape
        self.anchor = resolvedAnchor
        self.customFrom = parsedCustomFrom
        self.customTo = parsedCustomTo
        self.windows = PeriodSlicer.resolve(
            shape: shape,
            anchor: resolvedAnchor,
            customFrom: parsedCustomFrom,
            customTo: parsedCustomTo,
            calendar: calendar
        )
    }

    @inline(__always)
    private static func normalizedPeriodInput(
        _ raw: String?
    ) -> String? {
        guard let raw else {
            return nil
        }

        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        return trimmed.isEmpty
            ? nil
            : trimmed
    }
}
