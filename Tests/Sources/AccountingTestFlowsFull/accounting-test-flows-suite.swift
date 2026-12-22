import TestFlows

enum AccountingTestFlowsSuite: TestFlowRegistry {
    static let title = "Accounting long-running test flows"

    static let flows: [TestFlow] = [
        periodConservationFlow,
        v2BooksFlow,
        equityRollforwardFlow,
        openingBalancesFlow,
        directAssemblerNetIncomeFlow,
        exampleDepreciationWriterFlow,
        exampleVATIntegrationFlow,
        exampleDepreciationIntegrationFlow,
        exampleAssetLifecycleFlow,
        nativeResolvedOutputIntegrationFlow,
    ]
}
