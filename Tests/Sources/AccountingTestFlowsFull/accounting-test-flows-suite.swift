import TestFlows

enum AccountingTestFlowsSuite {
    static let suite = TestSuite("accounting", title: "Accounting long-running test flows", tests: [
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
    ])
}
