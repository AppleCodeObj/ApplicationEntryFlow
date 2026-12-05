// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "ApplicationEntryFlow",
    platforms: [.iOS(.v16)],
    products: [.library(name: "ApplicationEntryFlow", type: .static, targets: ["ApplicationEntryFlow"])],
    dependencies: [
        .package(url: "https://github.com/AppleCodeObj/ApplicationRuntimeConfiguration.git", from: "1.0.1"),
        .package(url: "https://github.com/AppleCodeObj/SecureSessionStorage.git", from: "1.0.1"),
        .package(url: "https://github.com/AppleCodeObj/DynamicLoginEndpoint.git", from: "1.0.1"),
        .package(url: "https://github.com/AppleCodeObj/WebScriptMessageBridge.git", from: "1.0.1")
    ],
    targets: [.target(name: "ApplicationEntryFlow", dependencies: [
        .product(name: "ApplicationRuntimeConfiguration", package: "ApplicationRuntimeConfiguration"),
        .product(name: "SecureSessionStorage", package: "SecureSessionStorage"),
        .product(name: "DynamicLoginEndpoint", package: "DynamicLoginEndpoint"),
        .product(name: "WebScriptMessageBridge", package: "WebScriptMessageBridge")
    ])]
)
