// Fictional entries; see README.md for the hand-calculated results.

entry {
    id = 1
    date = 2024-01-05
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 2000.00
    }

    for (owner.alfa) in (BEivKapPrsPsk) {
        credit = 2000.00
    }
}

entry {
    id = 2
    date = 2024-02-01
    sort regular

    for (audit_expense) in (BMvaBeiVvpIna) {
        debit = 1200.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 1200.00
    }
}

entry {
    id = 3
    date = 2024-06-01
    sort regular

    for (audit_revenue) in (BVorDebHad) {
        debit = 1000.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 1000.00
    }
}

entry {
    id = 4
    date = 2024-12-31
    sort regular

    for (audit_expense) in (WAfsAmvBei) {
        debit = 240.00
    }

    for (audit_expense) in (BMvaBeiCaeAfs) {
        credit = 240.00
    }
}
