import Foundation

public enum PeriodSlicer {}

@inline(__always)
public func filterEntries(_ src: [LinkedEntry], within w: PeriodWindow) -> [LinkedEntry] {
    src.filter { within($0.date, window: w) }
}

@inline(__always)
public func within(_ date: Date, window w: PeriodWindow) -> Bool {
    if let f = w.from, date < f { return false }
    if let t = w.to,   date > t { return false }
    return true
}
