entry {
    id = 9980
    date = 2026-01-20
    sort regular
    details { Sold for 11500.00 and 2415.00 VAT. }
    for (audit_bank) in (BLimBanRba) { debit = 13915.00 }
    for (demo_machines#gain_early) in (BMvaBeiCaeDca) { debit = 20000.00 }
    for (demo_machines#gain_early) in (BMvaBeiVvpDes) { credit = 30000.00 }
    for (demo_machines#gain_early) in (BSchBepBtwOla) { credit = 2415.00 }
    for (demo_machines#gain_early) in (WAfsRvmBei) { credit = 1500.00 }
}

entry {
    id = 9981
    date = 2026-01-20
    sort regular
    details { Sold for 7500.00 and 1575.00 VAT. }
    for (audit_bank) in (BLimBanRba) { debit = 9075.00 }
    for (demo_machines#loss_early) in (BMvaBeiCaeDca) { debit = 20000.00 }
    for (demo_machines#loss_early) in (BMvaBeiVvpDes) { credit = 30000.00 }
    for (demo_machines#loss_early) in (BSchBepBtwOla) { credit = 1575.00 }
    for (demo_machines#loss_early) in (WAfsRvmBei) { debit = 2500.00 }
}

entry {
    id = 9982
    date = 2026-01-20
    sort regular
    details { Sold for 7000.00 and 1470.00 VAT. }
    for (audit_bank) in (BLimBanRba) { debit = 8470.00 }
    for (demo_machines#gain_late) in (BMvaBeiCaeDca) { debit = 25000.00 }
    for (demo_machines#gain_late) in (BMvaBeiVvpDes) { credit = 30000.00 }
    for (demo_machines#gain_late) in (BSchBepBtwOla) { credit = 1470.00 }
    for (demo_machines#gain_late) in (WAfsRvmBei) { credit = 2000.00 }
}

entry {
    id = 9983
    date = 2026-01-20
    sort regular
    details { Sold for 3500.00 and 735.00 VAT. }
    for (audit_bank) in (BLimBanRba) { debit = 4235.00 }
    for (demo_machines#loss_late) in (BMvaBeiCaeDca) { debit = 25000.00 }
    for (demo_machines#loss_late) in (BMvaBeiVvpDes) { credit = 30000.00 }
    for (demo_machines#loss_late) in (BSchBepBtwOla) { credit = 735.00 }
    for (demo_machines#loss_late) in (WAfsRvmBei) { debit = 1500.00 }
}
