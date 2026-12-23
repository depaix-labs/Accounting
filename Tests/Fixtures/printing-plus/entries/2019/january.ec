// Printing Plus, the transactions of January; see README.md.

entry {
    id = 1
    date = 2019-01-03
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 20000.00
    }

    for (owner.alfa) in (BEivKapPrsPsk) {
        credit = 20000.00
    }
}

entry {
    id = 2
    date = 2019-01-05
    sort regular

    for (audit_expense) in (BMvaBeiVvpIna) {
        debit = 3500.00
    }

    for (audit_expense) in (BSchCreHac) {
        credit = 3500.00
    }
}

entry {
    id = 3
    date = 2019-01-09
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 4000.00
    }

    for (audit_revenue) in (BSchCreVbk) {
        credit = 4000.00
    }
}

entry {
    id = 4
    date = 2019-01-10
    sort regular

    for (audit_revenue) in (BVorDebHad) {
        debit = 5500.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 5500.00
    }
}

entry {
    id = 5
    date = 2019-01-12
    sort regular

    for (audit_expense) in (WBedHuiGwe) {
        debit = 300.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 300.00
    }
}

entry {
    id = 6
    date = 2019-01-14
    sort regular

    for (owner.alfa) in (BEivKapProPok) {
        debit = 100.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 100.00
    }
}

entry {
    id = 7
    date = 2019-01-17
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 2800.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 2800.00
    }
}

entry {
    id = 8
    date = 2019-01-18
    sort regular

    for (audit_expense) in (BSchCreHac) {
        debit = 3500.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 3500.00
    }
}

entry {
    id = 9
    date = 2019-01-20
    sort regular

    for (audit_expense) in (WPerLesLon) {
        debit = 3600.00
    }

    for (audit_bank) in (BLimBanRba) {
        credit = 3600.00
    }
}

entry {
    id = 10
    date = 2019-01-23
    sort regular

    for (audit_bank) in (BLimBanRba) {
        debit = 5500.00
    }

    for (audit_revenue) in (BVorDebHad) {
        credit = 5500.00
    }
}

entry {
    id = 11
    date = 2019-01-27
    sort regular

    for (audit_revenue) in (BVorDebHad) {
        debit = 1200.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 1200.00
    }
}

entry {
    id = 12
    date = 2019-01-30
    sort regular

    for (audit_expense) in (BVorOvaVok) {
        debit = 500.00
    }

    for (audit_expense) in (BSchCreHac) {
        credit = 500.00
    }
}
