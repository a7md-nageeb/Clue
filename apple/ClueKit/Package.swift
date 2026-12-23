// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ClueKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ClueKit", targets: ["ClueKit"]),
        .library(name: "ClueSupabase", targets: ["ClueSupabase"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", exact: "7.12.1"),
        .package(url: "https://github.com/supabase/supabase-swift", exact: "2.55.8"),
        .package(url: "https://github.com/google/GoogleSignIn-iOS", from: "8.0.0"),
    ],
    targets: [
        // Local notes, sync rules and the sync engine. No network code, so it
        // can be tested against the shared fixtures without a server.
        .target(
            name: "ClueKit",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")]
        ),
        // The Supabase backend and sign-in, behind ClueKit's SyncBackend.
        .target(
            name: "ClueSupabase",
            dependencies: [
                "ClueKit",
                .product(name: "Supabase", package: "supabase-swift"),
                .product(name: "GoogleSignIn", package: "GoogleSignIn-iOS"),
            ]
        ),
        // Talks to a real Supabase. Skipped unless CLUE_SUPABASE_URL and
        // CLUE_SUPABASE_KEY are set; see Tests/ClueSupabaseTests.
        .testTarget(
            name: "ClueSupabaseTests",
            dependencies: [
                "ClueKit",
                "ClueSupabase",
                .product(name: "Supabase", package: "supabase-swift"),
            ]
        ),
        .testTarget(
            name: "ClueKitTests",
            dependencies: ["ClueKit", .product(name: "GRDB", package: "GRDB.swift")]
        ),
    ]
)
