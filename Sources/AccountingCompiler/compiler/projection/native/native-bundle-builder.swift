import Accounting
import Foundation

public enum NativeBundleBuilder {
    /// The statements of one window, with everything before it as its opening.
    public static func buildPeriodBundle(
        source: PeriodSource,
        kind: PeriodKind,
        window: PeriodWindow,
        cut: AssembleCut,
        omslag: OmslagMode,
        entity: BusinessEntity = .vof,
        calendar: Calendar
    ) throws -> StatementBundle {
        let prepared = try PeriodAssembler.prepareValidatedPeriod(
            windows: PeriodSlicer.resolve(
                shape: .init(kind: .custom),
                customFrom: window.from,
                customTo: window.to,
                calendar: calendar
            ),
            source: source,
            calendar: calendar
        )

        return try PeriodAssembler.buildValidatedCurrentBundle(
            prepared: prepared,
            anchor: window.to ?? Date(),
            result: source.result,
            cut: cut,
            omslag: omslag,
            entity: entity,
            shape: .init(kind: kind),
            calendar: calendar
        )
    }
}
