import Accounting
import Foundation

extension NativeRenderOptions {
    @inlinable
    func presentationOptions() -> PresentationPrintOptions {
        .init(
            caption: caption,
            detail: detail,
            showMatchedCodes: false,
            showEntityBreakdown: showEntityBreakdown,
            periodShape: periodShape
        )
    }
}
