// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VedikaWidgets",
    platforms: [.iOS(.v15), .macOS(.v12), .watchOS(.v8)],
    products: [.library(name: "VedikaWidgets", targets: ["VedikaWidgets"])],
    targets: [
        .target(name: "VedikaWidgets"),
    ]
)
