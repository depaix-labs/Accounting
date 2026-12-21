entity {
    use alias alfa
    display { Alfa }

    ownership {
        effective_date = 2024-12-01
        percentage = 50.00
    }

    rollforward {
        change {
            effective_date = 2025-01-01
            percentage = 40.00
        }

        change {
            effective_date = 2025-03-01
            percentage = 50.00
        }
    }
}

entity {
    use alias bravo
    display { Bravo }

    ownership {
        effective_date = 2024-12-01
        percentage = 50.00
    }

    rollforward {
        change {
            effective_date = 2025-01-01
            percentage = 40.00
        }

        change {
            effective_date = 2025-03-01
            percentage = 50.00
        }
    }
}

entity {
    use alias shared
    collapses

    display { Shared }

    ownership {
        effective_date = 2024-12-01
        percentage = 0.00
    }

    rollforward {
        change {
            effective_date = 2025-01-01
            percentage = 20.00
            divide {
                owner.alfa(50.00)
                owner.bravo(50.00)
            }
        }

        change {
            effective_date = 2025-03-01
            percentage = 0.00
        }
    }
}
