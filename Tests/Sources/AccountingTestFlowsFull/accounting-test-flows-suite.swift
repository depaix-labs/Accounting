import TestFlows

enum AccountingTestFlowsSuite: TestFlowRegistry {
    static let title = "Accounting long-running test flows"

    static let flows: [TestFlow] = [
        periodConservationFlow,
        v2BooksFlow,
        v2EquityFlow,
        equityRollforwardFlow,
        openingBalancesFlow,
        printingPlusFlow,
        directAssemblerNetIncomeFlow,
        exampleDepreciationWriterFlow,
        exampleVATIntegrationFlow,
        exampleDepreciationIntegrationFlow,
        exampleAssetLifecycleFlow,
        exampleAssetDisposalFlow,
        recordsFlow,
        figuresFlow,
        nativeResolvedOutputIntegrationFlow,
    ]
}
