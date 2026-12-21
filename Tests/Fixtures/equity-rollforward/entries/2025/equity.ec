// Fictional entries; see README.md for the hand-calculated results.

entry {
    id = 1
    date = 2025-01-10
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 1000.00
    }

    for (owner.alfa) in (BEivKapPrsPsk) {
        credit = 1000.00
    }
}

entry {
    id = 2
    date = 2025-02-10
    sort regular

    for (owner.alfa) in (BEivKapPrsPsk) {
        debit = 150.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 150.00
    }
}

entry {
    id = 3
    date = 2025-02-20
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 400.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 400.00
    }
}

entry {
    id = 4
    date = 2025-03-05
    sort regular

    for (owner.bravo) in (BEivKapProPok) {
        debit = 100.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 100.00
    }
}

entry {
    id = 5
    date = 2025-03-06
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 130.00
    }

    for (owner.bravo) in (BEivKapProPok) {
        credit = 130.00
    }
}

entry {
    id = 6
    date = 2025-03-20
    sort regular

    for (audit_expense) in (WBedAlkOal) {
        debit = 500.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 500.00
    }
}
