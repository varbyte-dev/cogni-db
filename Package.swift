// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sequeler",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SequelerCore", targets: ["SequelerCore"]),
        .library(name: "SequelerDrivers", targets: ["SequelerDrivers"]),
        .library(name: "SequelerUI", targets: ["SequelerUI"]),
        .executable(name: "CogniDB", targets: ["SequelerApp"])
    ],
    dependencies: [
        // SQLite toolkit — used by the SQLite driver (Phase 1).
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        // PostgreSQL wire-protocol client (Phase 2).
        .package(url: "https://github.com/vapor/postgres-nio.git", from: "1.21.0"),
        // MySQL/MariaDB wire-protocol client (Phase 2).
        .package(url: "https://github.com/vapor/mysql-nio.git", from: "1.7.0"),
        // Syntax-highlighting SQL editor (Phase 1 UI).
        .package(url: "https://github.com/ZeeZide/CodeEditor.git", from: "1.2.0")
    ],
    targets: [
        // MARK: Core — models, protocols, services. No UI, no drivers.
        .target(
            name: "SequelerCore",
            dependencies: []
        ),
        // MARK: Drivers — one engine implementation per database kind.
        .target(
            name: "SequelerDrivers",
            dependencies: [
                "SequelerCore",
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "PostgresNIO", package: "postgres-nio"),
                .product(name: "MySQLNIO", package: "mysql-nio")
            ]
        ),
        // MARK: UI — SwiftUI views. Depends on Core (never on Drivers directly).
        .target(
            name: "SequelerUI",
            dependencies: [
                "SequelerCore",
                .product(name: "CodeEditor", package: "CodeEditor")
            ]
        ),
        // MARK: App — entry point wiring everything together.
        .executableTarget(
            name: "SequelerApp",
            dependencies: [
                "SequelerCore",
                "SequelerDrivers",
                "SequelerUI"
            ]
        ),
        // MARK: Tests
        .testTarget(
            name: "SequelerCoreTests",
            dependencies: ["SequelerCore"]
        ),
        .testTarget(
            name: "SequelerDriversTests",
            dependencies: ["SequelerDrivers"]
        )
    ]
)
