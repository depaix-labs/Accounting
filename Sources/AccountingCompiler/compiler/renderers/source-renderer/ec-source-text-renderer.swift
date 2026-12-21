import Accounting
import Foundation
import SyntaxStyling

public enum ECSourceTextRenderer {}

extension ECSourceTextRenderer {
    public typealias Options = ECSourcePresentationOptions

    public static func render(
        files: [ECSourceFile],
        options: Options = .init(),
        theme: SyntaxTheme = .plain
    ) -> String {
        let document = ECSourcePresenter.present(
            files: files,
            options: options,
            theme: theme
        )

        return render(
            document: document,
            options: options
        )
    }

    public static func render(
        document: ECSourceDocument,
        options: Options = .init()
    ) -> String {
        ECSourceRendererShared.makeOutput(
            document: document,
            options: options,
            renderTitle: { $0 },
            renderSubtitle: { $0 },
            renderFilePath: { $0 },
            renderFileMeta: { $0 },
            renderRule: { length in
                String(repeating: "─", count: max(1, length))
            },
            renderBlockCaption: { $0 },
            renderLine: renderedLine
        )
    }

    private static func renderedLine(
        _ line: ECSourcePresentedLine,
        showLineNumbers: Bool,
        lineNumberWidth: Int
    ) -> String {
        guard showLineNumbers else {
            return line.text
        }

        let number = String(line.number)
        let padding = String(
            repeating: " ",
            count: max(0, lineNumberWidth - number.count)
        )

        return "\(padding)\(number) │ \(line.text)"
    }
}
