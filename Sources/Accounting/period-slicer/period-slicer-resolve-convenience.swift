import Foundation

extension PeriodSlicer {
    public static func resolve(
        shape requestedShape: PeriodShape,
        anchor rawAnchor: String?,
        customFrom rawCustomFrom: String?,
        customTo rawCustomTo: String?,
        defaultAnchor: @autoclosure () -> Date = Date(),
        now: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> ResolvedPeriodRequest {
        let calendar = periodCalendar(
            timeZone: timeZone
        )

        let trimmedAnchor = normalizedPeriodInput(rawAnchor)
        let trimmedCustomFrom = normalizedPeriodInput(rawCustomFrom)
        let trimmedCustomTo = normalizedPeriodInput(rawCustomTo)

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
                from: parsedCustomFrom,
                to: parsedCustomTo
            )
        }

        if requestedShape.kind == .custom,
           parsedCustomFrom == nil,
           parsedCustomTo == nil {
            throw PeriodAnchorParseError.missingCustomRange
        }

        let effectiveShape: PeriodShape = {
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

                guard effectiveShape.rangeToDate, !namesDay else {
                    return parsed
                }

                // "2025" or "2026Q2" names a whole period, so its to-date range runs
                // through today, or through its end once it has passed.
                let whole = Self.resolve(
                    shape: .init(kind: effectiveShape.kind),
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

        let windows = Self.resolve(
            shape: effectiveShape,
            anchor: resolvedAnchor,
            customFrom: parsedCustomFrom,
            customTo: parsedCustomTo,
            calendar: calendar
        )

        return .init(
            requestedShape: requestedShape,
            effectiveShape: effectiveShape,
            anchor: resolvedAnchor,
            customFrom: parsedCustomFrom,
            customTo: parsedCustomTo,
            windows: windows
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
