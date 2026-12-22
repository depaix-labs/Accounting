// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "AccountingBenchmarks",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "b_accounting", targets: ["AccountingBenchmark"]),
    ],
    dependencies: [
        .package(path: ".."),
        .package(url: "https://github.com/swift-lco/IO.git", branch: "master"),
        .package(url: "https://github.com/swift-lco/Readers.git", branch: "master"),
        .package(url: "https://github.com/swift-langs/Lexing.git", branch: "master"),
        .package(url: "https://github.com/swift-langs/Parsing.git", branch: "master"),
    ],
    targets: [
        .executableTarget(
            name: "AccountingBenchmark",
            dependencies: [
                .product(name: "AccountingParsers", package: "Accounting"),
                .product(name: "IO", package: "IO"),
                .product(name: "Readers", package: "Readers"),
                .product(name: "Lexing", package: "Lexing"),
                .product(name: "GrammarParsing", package: "Parsing"),
            ]
        ),
    ]
)
