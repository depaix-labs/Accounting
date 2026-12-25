import Foundation
import TestFlows

@main
enum AccountingSyntaxTestCLI {
    static func main() async {
        await TestFlowCLI.run(AccountingSyntaxTestSuite.suite)
    }
}
