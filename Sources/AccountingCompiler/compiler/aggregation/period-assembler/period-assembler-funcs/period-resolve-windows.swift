import Accounting
import Foundation

public extension PeriodAssembler {
    @inline(__always)
    static func resolveWindows(
        shape: PeriodShape,
        anchor: Date,
        calendar: Calendar
    ) -> PeriodWindows {
        PeriodSlicer.resolve(
            shape: shape,
            anchor: anchor,
            calendar: calendar
        )
    }

    @inline(__always)
    static func entriesForWindows(
        _ src: [LinkedEntry],
        _ w: PeriodWindows
    ) -> (
        historical: [LinkedEntry],
        window: [LinkedEntry],
        ytd: [LinkedEntry]
    ) {
        var historical: [LinkedEntry] = []
        var windowSlice: [LinkedEntry] = []
        var ytd: [LinkedEntry] = []

        historical.reserveCapacity(src.count)
        windowSlice.reserveCapacity(src.count)
        ytd.reserveCapacity(src.count)

        for re in src {
            let d = re.date

            if let history = w.historical, within(d, window: history) {
                historical.append(re)
            }

            if within(d, window: w.window) {
                windowSlice.append(re)
            }

            if within(d, window: w.ytd) {
                ytd.append(re)
            }
        }

        return (historical, windowSlice, ytd)
    }
}
