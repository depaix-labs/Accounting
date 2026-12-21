import Accounting
import Foundation
import IO
import Writers

extension TaxonomyLoader {
    public static func runCommand(
        _ launchPath: String,
        _ arguments: [String]
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments

        let stdout = Pipe()
        let stderr = Pipe()

        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
        } catch {
            throw TaxonomyProbeError.commandUnavailable(launchPath)
        }

        let stdoutData = stdout.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderr.fileHandleForReading.readDataToEndOfFile()

        process.waitUntilExit()

        let stdoutText = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderrText = String(data: stderrData, encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            let message = stderrText.isEmpty ? stdoutText : stderrText
            throw TaxonomyProbeError.commandFailed(TaxonomyShared.trim(message))
        }

        return stdoutText
    }

    public static func writeTempFile(
        data: Data,
        suffix: String
    ) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
        let fileURL = directory.appendingPathComponent(
            UUID().uuidString + "." + suffix
        )

        do {
            try FileWriter(fileURL).write(data)
            return fileURL
        } catch {
            throw TaxonomyProbeError.unableToWriteTempFile
        }
    }

    public static func unzipPath() throws -> String {
        let candidates = [
            "/usr/bin/unzip",
            "/bin/unzip",
            "/opt/homebrew/bin/unzip",
            "/usr/local/bin/unzip"
        ]

        for candidate in candidates {
            if FileSystem.default.isExecutable(URL(fileURLWithPath: candidate)) {
                return candidate
            }
        }

        throw TaxonomyProbeError.commandUnavailable("unzip")
    }
}
