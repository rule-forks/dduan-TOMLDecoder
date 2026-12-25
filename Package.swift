// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "dduan-TOMLDecoder",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .executable(name: "compliance", targets: ["compliance"]),
        .library(name: "TOMLDecoder", targets: ["TOMLDecoder"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/calendar", branch: "main", traits: ["Gregorian"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3339", branch: "main"),
        .package(url: "https://github.com/rule-codes/ordinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/text", branch: "main"),
        .package(url: "https://github.com/rule-codes/time", branch: "main"),
        .package(url: "https://github.com/rule-codes/toml", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "compliance",
            dependencies: [.target(name: "TOMLDecoder")]
        ),
        .target(
            name: "TOMLDecoder",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "Calendar", package: "calendar"),
                .product(name: "Calendar Gregorian", package: "calendar"),
                .product(name: "IETF RFC 3339", package: "ietf-rfc-3339"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Text", package: "text"),
                .product(name: "Time", package: "time"),
                .product(name: "TOML", package: "toml"),
            ]
        ),
        .target(
            name: "Resources",
            exclude: ["fixtures"]
        ),
        .target(
            name: "ProlepticGregorianTestHelpers",
            publicHeadersPath: "include"
        ),
        .testTarget(
            name: "TOMLDecoderTests",
            dependencies: [
                .target(name: "ProlepticGregorianTestHelpers"),
                .target(name: "Resources"),
                .target(name: "TOMLDecoder"),
            ],
            exclude: [
                "gyb",
                "invalid_fixtures",
                "valid_fixtures",
            ]
        ),
        .testTarget(
            name: "TOMLDecoder Fork Tests",
            dependencies: [.target(name: "TOMLDecoder")],
            exclude: ["Fixtures"]
        ),
    ],
    swiftLanguageModes: [.v6],
    cxxLanguageStandard: .cxx20
)

for target in package.targets where ![.system, .binary, .plugin, .macro, .test].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
