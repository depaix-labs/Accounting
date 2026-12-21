// Fictional entries; see README.md for the hand-calculated results.

entry {
    id = 5
    date = 2025-03-01
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 400.00
    }

    for (audit_revenue) in (BVorDebHad) {
        credit = 400.00
    }
}

entry {
    id = 6
    date = 2025-06-01
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 500.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 500.00
    }
}

entry {
    id = 7
    date = 2025-12-31
    sort regular

    for (audit_expense) in (WAfsAmvBei) {
        debit = 240.00
    }

    for (audit_expense) in (BMvaBeiCaeAfs) {
        credit = 240.00
    }
}
