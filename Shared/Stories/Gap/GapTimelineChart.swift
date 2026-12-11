//
//  GapTimelineChart.swift
//  Wireloom
//
//  When Each Side Reported, Chart B of the Coverage Gap panel
//  (Technotes/CoverageGapsDesign.md 5.2): a lane each for Left, Center and
//  Right; x from the first report to the end of the grouping window, or
//  now if later; a dot at each covering source's first article; the first
//  12 hours shaded (too early to tell); a dashed line at Now; and, for a
//  closed gap, the gap side's first report marked with its hour.
//
//  Drawn with plain shapes. VoiceOver reads its text summary, which takes
//  the chart's place at accessibility text sizes (design 12).
//

import SwiftUI

/// The When Each Side Reported header and the chart, or its text summary.
struct GapTimelineSection: View {

	let detail: CoverageGapDetail

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: CoverageGapStrings.whenEachSideReportedTitle)
			if dynamicTypeSize.isAccessibilitySize {
				SummaryParagraph(text: GapTimelineData(detail: detail).accessibilityText, role: .footnote, isSecondary: true)
			} else {
				GapTimelineChart(data: GapTimelineData(detail: detail))
			}
		}
	}
}

/// What the chart draws, in hours from the first report.
struct GapTimelineData {

	struct Point: Hashable {
		let side: CoverageGapSide
		let hours: Double
		let position: LeanScalePosition?
	}

	let points: [Point]
	/// The x axis's length in hours: the grouping window, or longer when now is later.
	let totalHours: Double
	let holdHours: Double
	let nowHours: Double
	/// A closed gap: its side and the hour of its first report, for the "31 h" mark.
	let closedMark: (side: CoverageGapSide, hours: Int)?
	let accessibilityText: String

	@MainActor init(detail: CoverageGapDetail) {
		let start = detail.firstReportDate
		var positionsBySourceID = [String: LeanScalePosition]()
		for sideDetail in detail.sides {
			for source in sideDetail.coveringSources {
				if let position = source.position {
					positionsBySourceID[source.id] = position
				}
			}
		}
		let points = detail.reports.map { report in
			Point(side: report.side, hours: max(0.0, report.date.timeIntervalSince(start) / 3600.0), position: positionsBySourceID[report.sourceID])
		}
		let windowHours = StorySettings.clusteringWindow.timeInterval / 3600.0
		let nowHours = max(0.0, detail.date.timeIntervalSince(start) / 3600.0)
		let latestPoint = points.map(\.hours).max() ?? 0.0
		self.points = points
		self.totalHours = max(windowHours, nowHours, latestPoint, 1.0)
		self.holdHours = max(0.0, detail.holdEnd.timeIntervalSince(start) / 3600.0)
		self.nowHours = nowHours
		if let gap = detail.gap, gap.isClosed, let hours = detail.closedSideFirstReportHours {
			self.closedMark = (side: gap.primarySide, hours: hours)
		} else {
			self.closedMark = nil
		}
		self.accessibilityText = Self.makeAccessibilityText(points: points)
	}

	/// The x axis's labels: every 6, 12 or 24 hours.
	var tickHours: [Int] {
		let step = totalHours <= 24.0 ? 6 : (totalHours <= 96.0 ? 12 : 24)
		return Array(stride(from: 0, through: Int(totalHours), by: step))
	}

	private static func makeAccessibilityText(points: [Point]) -> String {
		var rows = [(side: CoverageGapSide, firstHours: Int?, lastHours: Int?, count: Int)]()
		for side in CoverageGapSide.allCases {
			let hours = points.filter { $0.side == side }.map(\.hours)
			let first = hours.min().map { Int($0) }
			let last = hours.max().map { Int($0) }
			rows.append((side: side, firstHours: first, lastHours: last, count: hours.count))
		}
		return CoverageGapStrings.timelineAccessibility(rows: rows)
	}
}

/// The chart: lane names, then the plot.
struct GapTimelineChart: View {

	let data: GapTimelineData

	var body: some View {
		HStack(alignment: .top, spacing: 8.0) {
			laneNames
			GapTimelinePlot(data: data)
				.frame(height: GapTimelinePlot.plotHeight + GapTimelinePlot.axisHeight)
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: data.accessibilityText))
	}

	private var laneNames: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			ForEach(CoverageGapSide.allCases, id: \.self) { side in
				Text(verbatim: side.name)
					.font(SummaryTextRole.timestamp.font)
					.foregroundStyle(Color.secondary)
					.lineLimit(1)
					.frame(height: GapTimelinePlot.laneHeight, alignment: .leading)
			}
		}
		.frame(minWidth: GapChartMetrics.sideNameWidth - 8.0, alignment: .leading)
	}
}

/// The plot, laid out left to right and mirrored by hand in a right-to-left
/// layout, so its time axis follows the layout direction (design 12).
private struct GapTimelinePlot: View {

	static let laneHeight: CGFloat = 26.0
	static let plotHeight: CGFloat = laneHeight * 3.0
	static let axisHeight: CGFloat = 16.0
	static let pointSize: CGFloat = 8.0

	let data: GapTimelineData

	@Environment(\.layoutDirection) private var layoutDirection

	var body: some View {
		GeometryReader { proxy in
			GapTimelineCanvas(data: data, width: proxy.size.width, isMirrored: layoutDirection == .rightToLeft)
		}
		.environment(\.layoutDirection, .leftToRight)
	}
}

/// Everything in the plot, placed by position.
private struct GapTimelineCanvas: View {

	let data: GapTimelineData
	let width: CGFloat
	let isMirrored: Bool

	var body: some View {
		ZStack(alignment: .topLeading) {
			earlyBand
			laneLines
			nowLine
			points
			closedMark
			axisLabels
		}
		.frame(width: width, height: GapTimelinePlot.plotHeight + GapTimelinePlot.axisHeight, alignment: .topLeading)
	}

	private func x(forHours hours: Double) -> CGFloat {
		let fraction = CGFloat(min(max(hours / data.totalHours, 0.0), 1.0))
		let inset = GapTimelinePlot.pointSize / 2.0
		let position = inset + fraction * max(0.0, width - inset * 2.0)
		return isMirrored ? width - position : position
	}

	private func laneY(_ side: CoverageGapSide) -> CGFloat {
		let index = CoverageGapSide.allCases.firstIndex(of: side) ?? 0
		return GapTimelinePlot.laneHeight * (CGFloat(index) + 0.5)
	}

	private var earlyBand: some View {
		let startX = x(forHours: 0.0)
		let endX = x(forHours: data.holdHours)
		return Rectangle()
			.fill(Color.secondary.opacity(0.12))
			.frame(width: abs(endX - startX), height: GapTimelinePlot.plotHeight)
			.offset(x: min(startX, endX))
	}

	private var laneLines: some View {
		ForEach(CoverageGapSide.allCases, id: \.self) { side in
			Rectangle()
				.fill(Color.secondary.opacity(0.25))
				.frame(width: width, height: 1.0)
				.offset(y: laneY(side))
		}
	}

	private var nowLine: some View {
		let nowX = x(forHours: data.nowHours)
		return ZStack(alignment: .topLeading) {
			Path { path in
				path.move(to: CGPoint(x: nowX, y: 0.0))
				path.addLine(to: CGPoint(x: nowX, y: GapTimelinePlot.plotHeight))
			}
			.stroke(Color.secondary, style: StrokeStyle(lineWidth: 1.0, dash: [2.0, 2.0]))
			Text(verbatim: CoverageGapStrings.nowLabel)
				.font(Font.caption2)
				.foregroundStyle(Color.secondary)
				.fixedSize()
				.offset(x: nowX + 3.0, y: -2.0)
		}
	}

	private var points: some View {
		ForEach(Array(data.points.enumerated()), id: \.offset) { _, point in
			Circle()
				.fill(GapChartColors.color(for: point.position, side: point.side))
				.frame(width: GapTimelinePlot.pointSize, height: GapTimelinePlot.pointSize)
				.offset(x: x(forHours: point.hours) - GapTimelinePlot.pointSize / 2.0, y: laneY(point.side) - GapTimelinePlot.pointSize / 2.0)
		}
	}

	@ViewBuilder private var closedMark: some View {
		if let closedMark = data.closedMark {
			Text(verbatim: CoverageGapStrings.hoursAnnotation(closedMark.hours))
				.font(Font.caption2.weight(.semibold))
				.fixedSize()
				.offset(x: x(forHours: Double(closedMark.hours)) - 10.0, y: laneY(closedMark.side) - GapTimelinePlot.laneHeight / 2.0 - 4.0)
		}
	}

	private var axisLabels: some View {
		ForEach(data.tickHours, id: \.self) { hours in
			Text(verbatim: CoverageGapStrings.hoursAnnotation(hours))
				.font(Font.caption2)
				.foregroundStyle(Color.secondary)
				.fixedSize()
				.offset(x: x(forHours: Double(hours)) - 8.0, y: GapTimelinePlot.plotHeight + 2.0)
		}
	}
}
