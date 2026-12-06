// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentSwoop",
    platforms: [.macOS(.v14)],
    products: [
        // Codex integration engine (profile store, environment associations, guarded opening).
        .library(name: "CodexSwoopCore", targets: ["CodexSwoopCore"]),
        // Provider architecture: registry, providers, launch service, migration.
        .library(name: "AgentSwoopCore", targets: ["AgentSwoopCore"]),
        .executable(name: "AgentSwoop", targets: ["AgentSwoop"]),
        .executable(name: "agentswoop-checks", targets: ["CoreChecks"])
    ],
    targets: [
        .target(name: "CodexSwoopCore"),
        .target(name: "AgentSwoopCore", dependencies: ["CodexSwoopCore"]),
        .executableTarget(name: "AgentSwoop", dependencies: ["CodexSwoopCore", "AgentSwoopCore"]),
        .executableTarget(name: "CoreChecks", dependencies: ["CodexSwoopCore"], path: "Tests/CoreChecks"),
        .testTarget(name: "CodexSwoopCoreTests", dependencies: ["CodexSwoopCore"]),
        .testTarget(name: "AgentSwoopCoreTests", dependencies: ["AgentSwoopCore", "CodexSwoopCore"])
    ]
)
