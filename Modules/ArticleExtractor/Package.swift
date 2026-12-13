// swift-tools-version:6.2
import PackageDescription

let package = Package(
	name: "ArticleExtractor",
	platforms: [.macOS(.v15), .iOS(.v18)],
	products: [
		.library(
			name: "ArticleExtractor",
			type: .dynamic,
			targets: ["ArticleExtractor"])
	],
	dependencies: [
		.package(path: "../RSCore"),
		.package(path: "../RSWeb"),
		.package(path: "../ActivityLog"),
		.package(path: "../ErrorLog"),
		.package(path: "../Secrets")
	],
	targets: [
		.target(
			name: "ArticleExtractor",
			dependencies: [
				"RSCore",
				"RSWeb",
				"ActivityLog",
				"ErrorLog",
				"Secrets"
			],
			// Wireloom: the on-device reader view's scripts, and Readability's licence and source note.
			resources: [
				.copy("Readability/Readability.js"),
				.copy("ReaderViewExtraction.js"),
				.copy("Readability/Readability-LICENSE.txt"),
				.copy("Readability/Readability-Apache-License-2.0.txt"),
				.copy("Readability/Readability-SOURCE.txt")
			],
			swiftSettings: [
				.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
				.enableUpcomingFeature("InferIsolatedConformances"),
				.unsafeFlags(["-warnings-as-errors"])
			]
		),
		.testTarget(
			name: "ArticleExtractorTests",
			dependencies: ["ArticleExtractor"],
			swiftSettings: [.swiftLanguageMode(.v6)]
		)
	]
)
