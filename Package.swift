// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ROOVIE",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "ROOVIE", targets: ["Kadr"])],
    targets: [
        .target(name: "FilmCore", resources: [.copy("Resources/AwardCatalog.json"), .copy("Resources/MarathonCatalog.json")]),
        .executableTarget(name: "Kadr", dependencies: ["FilmCore"], resources: [.copy("Resources/BrandLogos"), .copy("Resources/PlatformLogos"), .copy("Resources/AwardImages"), .copy("Resources/ThirdPartyNotices.txt")]),
        .testTarget(name: "FilmCoreTests", dependencies: ["FilmCore"], resources: [.copy("search-fixture.json"), .copy("watchability-fixture.json"), .copy("movie-information-fixture.json"), .copy("movie-awards-fixture.json")])
    ]
)
