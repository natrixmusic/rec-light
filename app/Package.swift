// swift-tools-version:5.9
import PackageDescription

var doelen: [Target] = [
    .target(name: "Kern"),
    .executableTarget(name: "Kernproef", dependencies: ["Kern"]),
]
#if os(macOS)
doelen.append(.executableTarget(name: "RecLicht", dependencies: ["Kern"]))
#endif
let package = Package(name: "RecLicht", platforms: [.macOS(.v14)], targets: doelen)
