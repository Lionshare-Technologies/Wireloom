// swift-tools-version:6.2
import PackageDescription

let package = Package(
	name: "StoriesDatabase",
	platforms: [.macOS(.v15), .iOS(.v18)],
	products: [
		.library(
			name: "StoriesDatabase",
			type: .dynamic,
			targets: ["StoriesDatabase"])
	],
	dependencies: [
		.package(path: "../RSDatabase"),
		.package(path: "../StoryKit")
	],
	targets: [
		.target(
			name: "StoriesDatabase",
			dependencies: [
				"RSDatabase",
				"StoryKit"
			],
			swiftSettings: [
				.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
				.enableUpcomingFeature("InferIsolatedConformances"),
				.unsafeFlags(["-warnings-as-errors"])
			]
		),
		.testTarget(
			name: "StoriesDatabaseTests",
			dependencies: [
				"StoriesDatabase",
				"StoryKit"
			],
			swiftSettings: [
				.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
				.enableUpcomingFeature("InferIsolatedConformances")
			]
		)
	]
)
