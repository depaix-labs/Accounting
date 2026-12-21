import Accounting
import Foundation
import IO
import Readers

public enum ECSourceProjectReader {
    public static func read(
        at url: URL,
        relativeTo root: URL? = nil
    ) throws -> [ECSourceFile] {
        let rootURL = (root ?? url).standardizedFileURL
        let targetURL = url.standardizedFileURL

        let files: [URL]
        switch try FileInspector(targetURL).inspect().kind {
        case .directory:
            files = try ecFiles(at: targetURL)
        case .file where targetURL.pathExtension == "ec":
            files = [targetURL]
        default:
            files = []
        }

        return try files.map { fileURL in
            let source = try TextFileReader(fileURL).read(
                options: .init(
                    decoding: .utf8,
                    missingFilePolicy: .throwError,
                    newlineNormalization: .unix
                )
            ).text

            let relativePath = relativePathOf(
                fileURL,
                from: rootURL
            )

            return ECSourceFile(
                relativePath: relativePath,
                absolutePath: fileURL.path,
                blocks: ECSourceBlockExtractor.extract(from: source)
            )
        }
    }

    private static func relativePathOf(
        _ fileURL: URL,
        from rootURL: URL
    ) -> String {
        let filePath = fileURL.standardizedFileURL.path
        let rootPath = rootURL.standardizedFileURL.path

        if filePath.hasPrefix(rootPath + "/") {
            return String(filePath.dropFirst(rootPath.count + 1))
        }

        if filePath == rootPath {
            return fileURL.lastPathComponent
        }

        return fileURL.path
    }
}
