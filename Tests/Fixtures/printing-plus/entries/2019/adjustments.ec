// Printing Plus, the adjustments of 31 January; see README.md.

entry {
    id = 13
    date = 2019-01-31
    sort regular

    for (audit_expense) in (WBedKanKan) {
        debit = 100.00
    }

    for (audit_expense) in (BVorOvaVok) {
        credit = 100.00
    }
}

entry {
    id = 14
    date = 2019-01-31
    sort regular

    for (audit_expense) in (WAfsAmvBei) {
        debit = 75.00
    }

    for (audit_expense) in (BMvaBeiCaeAfs) {
        credit = 75.00
    }
}

entry {
    id = 15
    date = 2019-01-31
    sort regular

    for (audit_revenue) in (BSchCreVbk) {
        debit = 600.00
    }

    for (audit_revenue) in (WOmzNodOdh) {
        credit = 600.00
    }
}

entry {
    id = 16
    date = 2019-01-31
    sort regular

    for (audit_revenue) in (BVorOvaTor) {
        debit = 140.00
    }

    for (audit_revenue) in (WFbeRlmAre) {
        credit = 140.00
    }
}

entry {
    id = 17
    date = 2019-01-31
    sort regular

    for (audit_expense) in (WPerLesLon) {
        debit = 1500.00
    }

    for (audit_expense) in (BSchSalNet) {
        credit = 1500.00
    }
}
