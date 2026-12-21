import Accounting
import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// Small utils & formatting

public enum PadAlign {
    case left
    case right
}

public func pad(
    _ s: String,
    _ w: Int,
    _ a: PadAlign = .left
) -> String {
    let len = s.count
    if len >= w {
        return s
    }

    let spaces = String(
        repeating: " ",
        count: w - len
    )

    return a == .left
        ? (s + spaces)
        : (spaces + s)
}

public func absD(
    _ x: Decimal
) -> Decimal {
    x < 0 ? -x : x
}

public func roundD(
    _ x: Decimal,
    digits: Int = 2
) -> Decimal {
    var v = x
    var out = Decimal()

    NSDecimalRound(
        &out,
        &v,
        digits,
        .plain
    )

    return out
}

public func fmtDec(
    _ x: Decimal,
    digits: Int = 2
) -> String {
    let rounded = roundD(
        x,
        digits: digits
    )

    let nf = NumberFormatter()
    nf.locale = Locale(identifier: "nl_NL")
    nf.numberStyle = .decimal
    nf.minimumFractionDigits = digits
    nf.maximumFractionDigits = digits

    let magnitude = absD(rounded)
    let rendered = nf.string(
        from: magnitude as NSDecimalNumber
    ) ?? magnitude.description

    if rounded < 0 {
        return "(\(rendered))"
    }

    return rendered
}

public func fmtPct(
    _ p: Decimal,
    digits: Int = 2
) -> String {
    "\(fmtDec(p * 100, digits: digits))%"
}
