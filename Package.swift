// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LLNotificationService",
    platforms: [
       .macOS(.v13)
    ],
    dependencies: [
        // 💧 A server-side Swift web framework.
        .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0"),
        // 🗄 An ORM for SQL and NoSQL databases.
        .package(url: "https://github.com/vapor/fluent.git", from: "4.9.0"),
        // 🪶 Fluent driver for SQLite.
        .package(url: "https://github.com/vapor/fluent-sqlite-driver.git", from: "4.6.0"),
        // 🔵 Non-blocking, event-driven networking for Swift. Used for custom executors
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.65.0"),
        //
//        .package(url: "https://github.com/beemol/LLApiService.git", branch: "main"),
//        .package(path: "../LLApiService"),
//        //
//        .package(url: "https://github.com/beemol/LLCore.git", branch: "main"),
//        .package(path: "../LLCore"),
        //
        //.package(url: "https://github.com/beemol/LLDomain.git", branch: "main"),
        .package(path: "../LLDomain"),
        //
        .package(url: "https://github.com/apple/swift-crypto.git", from: "4.0.0"),

    ],
    targets: [
        .executableTarget(
            name: "LLNotificationService",
            dependencies: [
                .product(name: "LLDomain", package: "LLDomain"),
//                .product(name: "LLApiService", package: "LLApiService"),
//                .product(name: "LLCore", package: "LLCore"),
                .product(name: "Fluent", package: "fluent"),
                .product(name: "FluentSQLiteDriver", package: "fluent-sqlite-driver"),
                .product(name: "Vapor", package: "vapor"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "LLNotificationServiceTests",
            dependencies: [
                .target(name: "LLNotificationService"),
                .product(name: "VaporTesting", package: "vapor"),
                .product(name: "LLDomain", package: "LLDomain"),
            ],
            swiftSettings: swiftSettings
        )
    ]
)

var swiftSettings: [SwiftSetting] { [
    .enableUpcomingFeature("ExistentialAny"),
] }
