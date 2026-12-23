// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Accounting",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "Accounting",
            targets: ["Accounting"]
        ),
        .library(
            name: "AccountingCompiler",
            targets: ["AccountingCompiler"]
        ),
        .library(
            name: "AccountingV2",
            targets: ["AccountingV2"]
        ),
        .library(name: "AccountingV2Books", targets: ["AccountingV2Books"]),
        .library(name: "AccountingSyntax", targets: ["AccountingSyntax"]),

        .executable(
            name: "ec",
            targets: ["ec"]
        ),
        .executable(
            name: "ec_v2",
            targets: ["ec_v2"]
        ),
        .executable(
            name: "eclsp",
            targets: ["eclsp"]
        ),
        .executable(
            name: "ecvparity",
            targets: ["ecvparity"]
        ),
        .library(name: "AccountingParsers", targets: ["AccountingParsers"]),
        .library(name: "AccountingV2Fixtures", targets: ["AccountingV2Fixtures"]),
    ],
    dependencies: [
        .package(url: "https://github.com/leviouwendijk/plate.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Math.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Primitives.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Methods.git", branch: "master"),
        .package(url: "https://github.com/swift-dsl/HTML.git", branch: "master"),
        .package(url: "https://github.com/swift-dsl/CSS.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Writers.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/IO.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Errors.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Terminal.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Interfaces.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Arguments.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Difference.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Position.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Readers.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Path.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Workspace.git", branch: "master"),
        .package(url: "https://github.com/swift-langs/Syntax.git", branch: "master"),
        .package(url: "https://github.com/swift-langs/Grammar.git", branch: "master"),
        .package(url: "https://github.com/swift-langs/Parsing.git", branch: "master"),
        .package(url: "https://github.com/swift-langs/Lexing.git", branch: "master"),
    ],
    targets: [
        .target(
            name: "AccountingValues",
            dependencies: [
                .product(name: "Primitives", package: "Primitives"),
            ]
        ),
        .target(
            name: "Accounting",
            dependencies: [
                "AccountingValues",
                .product(name: "Errors", package: "Errors"),
                .product(name: "plate", package: "plate"),
                .product(name: "Primitives", package: "Primitives"),
                .product(name: "Methods", package: "Methods"),
                .product(name: "HTML", package: "HTML"),
                .product(name: "CSS", package: "CSS"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "Terminal", package: "Terminal"),
                .product(name: "Arguments", package: "Arguments"),
                .product(name: "Path", package: "Path"),
            ],
        ),
        .target(
            name: "AccountingParsers",
            dependencies: [
                .product(name: "Grammar", package: "Grammar"),
                .product(name: "GrammarPrimitives", package: "Grammar"),
                .product(name: "GrammarParsing", package: "Parsing"),
                .product(name: "Lexing", package: "Lexing"),
                .product(name: "Errors", package: "Errors"),
                "Accounting",
                .product(name: "plate", package: "plate"),
                .product(name: "Primitives", package: "Primitives"),
                .product(name: "Methods", package: "Methods"),
                .product(name: "HTML", package: "HTML"),
                .product(name: "CSS", package: "CSS"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "Terminal", package: "Terminal"),
                .product(name: "Arguments", package: "Arguments"),
            ],
        ),
        .target(
            name: "AccountingSyntax",
            dependencies: [
                "AccountingParsers",
                .product(name: "Syntax", package: "Syntax"),
                .product(name: "SyntaxLSP", package: "Syntax"),
                .product(name: "SyntaxStyling", package: "Syntax"),
                .product(name: "Position", package: "Position"),
            ],
        ),
        .target(
            name: "AccountingCompiler",
            dependencies: [
                .product(name: "IO", package: "IO"),
                .product(name: "Errors", package: "Errors"),
                "Accounting",
                "AccountingParsers",
                "AccountingSyntax",
                .product(name: "SyntaxStyling", package: "Syntax"),
                .product(name: "plate", package: "plate"),
                .product(name: "Math", package: "Math"),
                .product(name: "Primitives", package: "Primitives"),
                .product(name: "Methods", package: "Methods"),
                .product(name: "HTML", package: "HTML"),
                .product(name: "CSS", package: "CSS"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "Terminal", package: "Terminal"),
                .product(name: "Arguments", package: "Arguments"),
                .product(name: "Position", package: "Position"),
                .product(name: "Readers", package: "Readers"),
                .product(name: "Path", package: "Path"),
                .product(name: "Workspace", package: "Workspace"),
            ],
        ),
        .target(
            name: "AccountingV2Books",
            dependencies: [
                "AccountingCompiler",
                "AccountingV2",
            ]
        ),
        .target(
            name: "AccountingV2",
            dependencies: [
                "AccountingValues",
                .product(name: "Primitives", package: "Primitives")
            ],
            path: "Sources/AccountingV2"
        ),
        .executableTarget(
            name: "ec",
            dependencies: [
                .product(name: "IO", package: "IO"),
                .product(name: "Errors", package: "Errors"),
                "Accounting",
                "AccountingParsers",
                "AccountingCompiler",
                "AccountingSyntax",
                .product(name: "plate", package: "plate"),
                .product(name: "Primitives", package: "Primitives"),
                .product(name: "Methods", package: "Methods"),
                .product(name: "HTML", package: "HTML"),
                .product(name: "CSS", package: "CSS"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "Terminal", package: "Terminal"),
                .product(name: "Interfaces", package: "Interfaces"),
                .product(name: "Arguments", package: "Arguments"),
            ],
            path: "Sources/EntryCompilerCLI"
        ),
        .executableTarget(
            name: "ec_v2",
            dependencies: [
                "AccountingV2",
                "AccountingV2Books",
                "AccountingCompiler",
                "AccountingV2Fixtures",
                .product(name: "Arguments", package: "Arguments")
            ],
            path: "Sources/EntryCompilerV2CLI"
        ),
        .executableTarget(
            name: "eclsp",
            dependencies: [
                "Accounting",
                "AccountingCompiler",
                "AccountingParsers",
                "AccountingSyntax",
            ],
            path: "Sources/EntryCompilerLSP"
        ),
        .executableTarget(
            name: "ecvparity",
            dependencies: [
                "Accounting",
                .product(name: "Difference", package: "Difference"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "Interfaces", package: "Interfaces"),
                .product(name: "Arguments", package: "Arguments"),
                .product(name: "Terminal", package: "Terminal"),
            ],
            path: "Sources/EntryCompilerParity"
        ),
        .target(
            name: "AccountingV2Fixtures",
            dependencies: ["AccountingV2"],
            path: "Sources/AccountingV2Fixtures"
        ),
    ]
)

for target in package.targets {
    switch target.type {
    case .regular, .executable, .test, .macro:
        var settings = target.swiftSettings ?? []

        settings.append(
            .treatAllWarnings(as: .error)
        )

        settings.append(
            .unsafeFlags(
                [
                    "-continue-building-after-errors"
                ]
            )
        )

        target.swiftSettings = settings

    case .plugin, .system, .binary:
        break

    @unknown default:
        break
    }
}
