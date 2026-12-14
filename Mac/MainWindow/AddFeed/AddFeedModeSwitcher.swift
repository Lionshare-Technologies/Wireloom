//
//  AddFeedModeSwitcher.swift
//  Wireloom
//
//  The two-segment switch at the top of the Add Feed sheet, Browse Sources ·
//  Enter Address (Technotes/PrePublishDesign.md 3.2, frame 3f). Enter
//  Address is the sheet's own content from AddFeedSheet.xib, unchanged;
//  Browse Sources is the source picker. The switcher puts the switch above
//  whichever is showing and gives the sheet that mode's size, so the xib
//  and the rest of AddFeedWindowController stay as they are.
//

import AppKit
import SwiftUI

@MainActor final class AddFeedModeSwitcher: NSObject {

	private weak var window: NSWindow?
	/// The xib's content view: the address, name and folder fields with Cancel and Add.
	private let addressView: NSView
	private let addressSize: NSSize
	private weak var addressFirstResponder: NSView?
	private let close: () -> Void

	private let containerView = NSView(frame: NSRect.zero)
	private let segmentedControl: NSSegmentedControl
	private var browseView: NSView?
	private weak var shownView: NSView?
	private var shownViewConstraints = [NSLayoutConstraint]()

	private static let switchWidth: CGFloat = 300.0
	private static let switchTopPadding: CGFloat = 14.0
	private static let switchBottomPadding: CGFloat = 12.0
	/// The sheet in Browse Sources: 560 points wide, as designed.
	private static let browseSize = NSSize(width: 560.0, height: 600.0)

	/// - Parameters:
	///   - window: The Add Feed sheet, loaded from its xib and not yet shown.
	///   - addressFirstResponder: The address field, which takes the keyboard in Enter Address.
	///   - close: Ends the sheet: the picker's Cancel, and after it has subscribed.
	init?(window: NSWindow, addressFirstResponder: NSView?, close: @escaping () -> Void) {
		guard let addressView = window.contentView else {
			return nil
		}
		self.window = window
		self.addressView = addressView
		let fittingSize = addressView.fittingSize
		self.addressSize = NSSize(width: max(addressView.frame.width, fittingSize.width), height: max(addressView.frame.height, fittingSize.height))
		self.addressFirstResponder = addressFirstResponder
		self.close = close
		self.segmentedControl = NSSegmentedControl(labels: AddFeedMode.allCases.map { $0.title }, trackingMode: .selectOne, target: nil, action: nil)
		super.init()
	}

	/// Puts the switch into the sheet and shows `mode`. Call once, before the sheet is shown.
	func install(mode: AddFeedMode) {
		guard let window else {
			return
		}
		segmentedControl.target = self
		segmentedControl.action = #selector(modeDidChange(_:))
		segmentedControl.segmentDistribution = .fillEqually
		segmentedControl.translatesAutoresizingMaskIntoConstraints = false

		containerView.frame = addressView.frame
		containerView.addSubview(segmentedControl)
		window.contentView = containerView
		NSLayoutConstraint.activate([
			segmentedControl.topAnchor.constraint(equalTo: containerView.topAnchor, constant: Self.switchTopPadding),
			segmentedControl.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
			segmentedControl.widthAnchor.constraint(equalToConstant: Self.switchWidth)
		])

		show(mode, animated: false)
	}

	// MARK: - Actions

	@objc func modeDidChange(_ sender: Any?) {
		guard let mode = AddFeedMode(rawValue: segmentedControl.selectedSegment) else {
			return
		}
		show(mode, animated: true)
	}
}

private extension AddFeedModeSwitcher {

	var headerHeight: CGFloat {
		Self.switchTopPadding + segmentedControl.fittingSize.height + Self.switchBottomPadding
	}

	func contentSize(for mode: AddFeedMode) -> NSSize {
		switch mode {
		case .browseSources:
			Self.browseSize
		case .enterAddress:
			NSSize(width: addressSize.width, height: addressSize.height + headerHeight)
		}
	}

	func view(for mode: AddFeedMode) -> NSView {
		switch mode {
		case .browseSources:
			if let browseView {
				return browseView
			}
			let newBrowseView = makeBrowseView()
			browseView = newBrowseView
			return newBrowseView
		case .enterAddress:
			return addressView
		}
	}

	/// The source picker, without its header. The switch is disabled while it subscribes.
	func makeBrowseView() -> NSView {
		let pickerView = SourcePickerView(mode: .addFeed, subscribingDidChange: { [weak self] isSubscribing in
			self?.segmentedControl.isEnabled = !isSubscribing
		}, close: close)
		let hostingView = NSHostingView(rootView: pickerView)
		// The sheet's size is set here, not by the picker's contents.
		hostingView.sizingOptions = []
		return hostingView
	}

	func show(_ mode: AddFeedMode, animated: Bool) {
		guard let window else {
			return
		}
		segmentedControl.selectedSegment = mode.rawValue
		let newSize = contentSize(for: mode)
		let isGrowing = newSize.height >= containerView.frame.height

		// The sheet is never smaller than what it holds: it grows before the
		// larger content goes in, and shrinks after the smaller one has.
		if isGrowing {
			resize(window, to: newSize, animated: animated)
		}
		install(view(for: mode))
		if !isGrowing {
			resize(window, to: newSize, animated: animated)
		}

		window.recalculateKeyViewLoop()
		if mode == .enterAddress, let addressFirstResponder {
			window.makeFirstResponder(addressFirstResponder)
		}
	}

	/// Puts `view` under the switch, in place of what was there.
	func install(_ view: NSView) {
		guard view !== shownView else {
			return
		}
		NSLayoutConstraint.deactivate(shownViewConstraints)
		shownView?.removeFromSuperview()

		view.translatesAutoresizingMaskIntoConstraints = false
		containerView.addSubview(view)
		shownViewConstraints = [
			view.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: Self.switchBottomPadding),
			view.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
			view.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
			view.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
		]
		NSLayoutConstraint.activate(shownViewConstraints)
		shownView = view
	}

	/// Sets the sheet's content size. A sheet that is showing keeps its top edge and its centre.
	func resize(_ window: NSWindow, to contentSize: NSSize, animated: Bool) {
		guard window.isVisible else {
			window.setContentSize(contentSize)
			return
		}
		let oldFrame = window.frame
		var newFrame = window.frameRect(forContentRect: NSRect(origin: NSPoint.zero, size: contentSize))
		newFrame.origin.x = oldFrame.midX - newFrame.width / 2.0
		newFrame.origin.y = oldFrame.maxY - newFrame.height
		window.setFrame(newFrame, display: true, animate: animated)
	}
}
