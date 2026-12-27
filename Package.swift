// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TalCual",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "TalCual", targets: ["TalCual"])
    ],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.0"),
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", exact: "1.1.1")
    ],
    targets: [
        .executableTarget(
            name: "TalCual",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "WhisperKit", package: "WhisperKit")
            ],
            path: "Sources/TalCual"
        ),
        .testTarget(
            name: "TalCualTests",
            dependencies: ["TalCual"],
            path: "Tests/TalCualTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
