// swift-tools-version:6.2
import PackageDescription

let package = Package(
	name: "StorySummarizer",
	platforms: [.macOS(.v15), .iOS(.v18)],
	products: [
		.library(
			name: "StorySummarizer",
			type: .dynamic,
			targets: ["StorySummarizer"])
	],
	dependencies: [
		.package(path: "../RSWeb"),
		.package(path: "../StoryKit")
	],
	targets: [
		.target(
			name: "StorySummarizer",
			dependencies: [
				"RSWeb",
				"StoryKit"
			],
			swiftSettings: [
				.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
				.enableUpcomingFeature("InferIsolatedConformances"),
				// Private Cloud Compute is off: it needs the iOS 27 / macOS 27 SDK
				// and a managed entitlement. See PrivateCloudSummaryClient.swift.
				// .define("WIRELOOM_PRIVATE_CLOUD_COMPUTE"),
				.unsafeFlags(["-warnings-as-errors"])
			]
		),
		.testTarget(
			name: "StorySummarizerTests",
			dependencies: [
				"StorySummarizer",
				"StoryKit"
			],
			swiftSettings: [
				.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
				.enableUpcomingFeature("InferIsolatedConformances")
			]
		)
	]
)
