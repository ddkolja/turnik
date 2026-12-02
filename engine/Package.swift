// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TurnikEngine",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [.library(name: "TurnikEngine", targets: ["TurnikEngine"])],
    targets: [
        .target(name: "TurnikEngine"),
        .testTarget(name: "TurnikEngineTests", dependencies: ["TurnikEngine"], resources: [.copy("Fixtures")]),
    ]
)
