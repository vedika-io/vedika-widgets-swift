// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "CustomerWidgetDemo", platforms: [.macOS(.v12)],
    products: [.executable(name: "customer-widget-demo", targets: ["CustomerDemo"])],
    dependencies: [.package(name: "VedikaWidgets", path: "..")],
    targets: [.executableTarget(name: "CustomerDemo", dependencies: [.product(name: "VedikaWidgets", package: "VedikaWidgets")])]
)
