// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PushupCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PushupCore", targets: ["PushupCore"])],
    targets: [
        .target(name: "PushupCore"),
        .testTarget(name: "PushupCoreTests", dependencies: ["PushupCore"], resources: [.copy("Fixtures")])
    ]
)
