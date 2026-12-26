// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Recado",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "Recado", targets: ["Recado"])
    ],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.0"),
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", exact: "1.1.1")
    ],
    targets: [
        .executableTarget(
            name: "Recado",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "WhisperKit", package: "WhisperKit")
            ],
            path: "Sources/Recado"
        ),
        .testTarget(
            name: "RecadoTests",
            dependencies: ["Recado"],
            path: "Tests/RecadoTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
