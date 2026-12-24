import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var kiaExclusionFlow: TestFlow {
        TestFlow(
            "accounting-kia-exclusion",
            tags: ["accounting", "kia", "parser"]
        ) {
            Step("an excluded asset doesn't count, and says why") {
                func unit(
                    _ alias: String,
                    kia: String
                ) -> String {
                    """
                        unit {
                            use alias \(alias)

                            display { \(alias) }

                            profile {
                                acquisition {
                                    date { year = 2024; month = 5; day = 14 }
                                    valuation { acquisition_cost { direct = 3000.00; indirect = 0.00 } }
                                }
                                commission_date { year = 2024; month = 5; day = 14 }
                            }

                            \(kia)
                        }

                    """
                }

                let entities = EntityStore(
                    Dictionary(
                        uniqueKeysWithValues: try ECModelFixtures.parseEntities(
                            "entity {\n    use alias vehicle\n\n"
                                + unit("van", kia: "kia { shares { percentage { owner.alfa = 100.00 } } }")
                                + unit("car", kia: "kia { excluded { Passenger car } }")
                                + "}\n",
                            fileURL: URL(fileURLWithPath: "/project/config/entities/objects/usable/vehicle.ec")
                        ).map { ($0.key, $0) }
                    )
                )

                guard let config = KIAConfigs.netherlands(year: 2024) else {
                    try Expect.true(false, "kia.config-2024")
                    return
                }

                let result = KIAAssetAssessor.assess(
                    entities: entities,
                    taxYear: 2024,
                    config: config,
                    calendar: periodCalendar(timeZone: ECModelFixtures.utc)
                )

                try Expect.equal(result.qualified.map(\.totalAmount), [3000], "kia.only-the-van")
                try Expect.true(
                    result.excluded.contains { $0.reason == .declaredExcluded("Passenger car") },
                    "kia.reason"
                )
            }
        }
    }
}
