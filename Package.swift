// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacSenses",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Atualização automática dentro do app (fora da App Store).
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.0"),
    ],
    targets: [
        // Núcleo sem interface: sensor, detector de batida, classificador esquerda/direita, agrupador.
        .target(
            name: "MacSensesCore",
            path: "Sources/MacSensesCore",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "MacSenses",
            dependencies: ["MacSensesCore", .product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/MacSenses",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ApplicationServices"),
                // Sparkle.framework fica em MacSenses.app/Contents/Frameworks (o build.sh copia).
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(
            name: "MacSensesCoreTests",
            dependencies: ["MacSensesCore"],
            path: "Tests/MacSensesCoreTests",
            resources: [.copy("Fixtures")]
        ),
    ]
)
