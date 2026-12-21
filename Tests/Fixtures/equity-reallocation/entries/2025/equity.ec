// Fictional entries; see README.md for the hand-calculated results.

entry {
    id = 1
    date = 2025-01-10
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 1000.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 1000.00
    }
}

entry {
    id = 2
    date = 2025-02-05
    sort regular

    for (owner.shared) in (BEivKapProPok) {
        debit = 300.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 300.00
    }
}

entry {
    id = 3
    date = 2025-03-10
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 100.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 100.00
    }
}
