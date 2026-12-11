// swift-tools-version:6.2
import PackageDescription

let package = Package(
	name: "StoryKit",
	platforms: [.macOS(.v15), .iOS(.v18)],
	products: [
		.library(
			name: "StoryKit",
			type: .dynamic,
			targets: ["StoryKit"])
	],
	targets: [
		.target(
			name: "StoryKit",
			swiftSettings: [
				.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
				.enableUpcomingFeature("InferIsolatedConformances"),
				.unsafeFlags(["-warnings-as-errors"])
			]
		),
		.testTarget(
			name: "StoryKitTests",
			dependencies: ["StoryKit"],
			resources: [.copy("Resources")])
	]
)
