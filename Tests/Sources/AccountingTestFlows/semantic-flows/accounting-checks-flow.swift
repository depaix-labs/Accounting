import Accounting
import AccountingCompiler
import AccountingParsers
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// `checks { … }` in the settings: lines of 0 are allowed, warned about or refused.
    static var accountingChecksFlow: TestFlow {
        TestFlow("accounting-checks", tags: ["accounting", "settings"]) {
            Step("settings read checks; without them, everything is allowed") {
                let plain = try ECModelFixtures.parseSettings()
                try Expect.equal(plain.checks, CheckSettings(), "default")

                let source = ECModelFixtures.semanticSettingsSource.replacingOccurrences(
                    of: "settings {",
                    with: "settings {\n    checks {\n        zero_amounts = warning\n        warnings_as_errors = true\n    }"
                )
                let settings = try ECModelFixtures.parseSettings(source)
                try Expect.equal(settings.checks, CheckSettings(zeroAmounts: .warning, warningsAsErrors: true), "read")

                let wrong = ECModelFixtures.semanticSettingsSource.replacingOccurrences(
                    of: "settings {",
                    with: "settings {\n    checks { zero_amounts = sometimes }"
                )
                do {
                    _ = try ECModelFixtures.parseSettings(wrong)
                    try Expect.true(false, "an unknown level is refused")
                } catch {
                    try Expect.true("\(error)".contains("allow, warning or error"), "names the levels: \(error)")
                }
            }

            Step("a line of 0 is allowed, a warning or an error, as the settings say") {
                let linked = try ECModelFixtures.linkEntries("""
                entry {
                    id = 9301
                    date = 2026-08-15
                    for (bank_fixture) in (BLimBanRba) { debit = 10.00 }
                    for (cash_fixture) in (BLimKasKas) { debit = 0.00 }
                    for (revenue_fixture) in (WOmzNodOdh) { credit = 10.00 }
                }
                """)
                var settings = try ECModelFixtures.parseSettings()
                try Expect.equal(try EntryCompileDriver.checks(linked, settings: settings).count, 0, "allow")

                settings.checks.zeroAmounts = .warning
                let warnings = try EntryCompileDriver.checks(linked, settings: settings)
                try Expect.equal(warnings.count, 1, "warning")
                try Expect.true(warnings[0].message.contains("9301") && warnings[0].message.contains("BLimKasKas"), "names entry and account")

                settings.checks.zeroAmounts = .error
                do {
                    _ = try EntryCompileDriver.checks(linked, settings: settings)
                    try Expect.true(false, "error refuses")
                } catch let error as CompileWarningsError {
                    try Expect.equal(error.warnings.count, 1, "error")
                }
            }
        }
    }
}
