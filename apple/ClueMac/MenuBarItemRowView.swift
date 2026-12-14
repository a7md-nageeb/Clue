// The menu bar note row.
import AppKit

private final class NonInteractiveImageView: NSImageView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class NonInteractiveLabel: NSTextField {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The native menu row's measurements, so our rows match "Open Clue".
enum MenuRowMetrics {
  static let height: CGFloat = 24
  /// Where AppKit starts a title, and where the right-hand items end.
  static let inset: CGFloat = 16
  /// The highlight: a rounded bar 5 pt in from the menu's sides.
  static let highlightInset: CGFloat = 5
  static let highlightRadius: CGFloat = 6

  static func drawHighlight(in bounds: NSRect) {
    NSColor.controlAccentColor.setFill()
    NSBezierPath(
      roundedRect: bounds.insetBy(dx: highlightInset, dy: 0),
      xRadius: highlightRadius, yRadius: highlightRadius
    ).fill()
  }
}

final class MenuBarItemRowView: NSView {
  static let titleInset = MenuRowMetrics.inset

  var onActivate: (() -> Void)?

  private let content: String
  /// The icon's color when the row isn't highlighted.
  private let tint: NSColor
  private let iconView = NonInteractiveImageView()
  private let titleField = NonInteractiveLabel(labelWithString: "")
  private let copyIconView = NonInteractiveImageView()
  private var trackingArea: NSTrackingArea?
  private var isHovered = false

  init(icon: NSImage?, tint: NSColor = .labelColor, title: String, content: String) {
    self.content = content
    self.tint = tint
    super.init(frame: NSRect(x: 0, y: 0, width: 240, height: MenuRowMetrics.height))
    // AppKit widens the row to the menu, so every row's right edge matches.
    autoresizingMask = [.width]
    setupViews(icon: icon, title: title)
    updateAppearance(highlighted: false)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  private func setupViews(icon: NSImage?, title: String) {
    iconView.image = icon
    iconView.imageScaling = .scaleProportionallyDown
    iconView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(iconView)

    titleField.stringValue = title
    titleField.lineBreakMode = .byTruncatingTail
    titleField.font = NSFont.menuFont(ofSize: NSFont.systemFontSize)
    titleField.isEnabled = false
    titleField.translatesAutoresizingMaskIntoConstraints = false
    addSubview(titleField)

    copyIconView.image = Self.symbol("doc.on.doc", String(localized: "Copy", table: "ClueMac"))
    copyIconView.imageScaling = .scaleProportionallyDown
    copyIconView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(copyIconView)

    NSLayoutConstraint.activate([
      // The same grid as the menu's own rows (the "All clues" groups and
      // the section labels): icon at the title inset, 8 pt gap, then text.
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.titleInset),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: 16),
      iconView.heightAnchor.constraint(equalToConstant: 16),

      titleField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
      titleField.centerYAnchor.constraint(equalTo: centerYAnchor),
      titleField.trailingAnchor.constraint(lessThanOrEqualTo: copyIconView.leadingAnchor, constant: -8),

      // Ends where the chevrons and ⌘Q end.
      copyIconView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -MenuRowMetrics.inset),
      copyIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      copyIconView.widthAnchor.constraint(equalToConstant: 14),
      copyIconView.heightAnchor.constraint(equalToConstant: 14),
    ])
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()

    if let trackingArea {
      removeTrackingArea(trackingArea)
    }

    trackingArea = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    if let trackingArea {
      addTrackingArea(trackingArea)
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    bounds.contains(point) ? self : nil
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override func mouseDown(with event: NSEvent) {
    updateAppearance(highlighted: true)
  }

  override func mouseUp(with event: NSEvent) {
    guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
    activateRow()
  }

  override func mouseEntered(with event: NSEvent) {
    isHovered = true
    updateAppearance(highlighted: true)
  }

  override func mouseExited(with event: NSEvent) {
    isHovered = false
    updateAppearance(highlighted: false)
  }

  override func resetCursorRects() {
    discardCursorRects()
    addCursorRect(bounds, cursor: .pointingHand)
  }

  func updateWidth(_ width: CGFloat) {
    let targetWidth = max(width, 200)
    if abs(frame.width - targetWidth) > 0.5 {
      setFrameSize(NSSize(width: targetWidth, height: MenuRowMetrics.height))
    }
  }

  /// True from a click until the menu closes; the controller skips its own sound then.
  private(set) var isConfirming = false

  /// Copies, then confirms it the way a Mac menu does: the copy icon turns
  /// into a checkmark and the row blinks once before the whole menu closes.
  private func activateRow() {
    guard !isConfirming else { return }
    isConfirming = true
    // The top menu, found now: copying rebuilds the rows, and this row may
    // sit in a group's submenu.
    var root = enclosingMenuItem?.menu
    while let parent = root?.supermenu { root = parent }
    copyToClipboard()
    Sounds.play(.copy)
    copyIconView.image = Self.symbol("checkmark", String(localized: "Copied", table: "ClueMac"))
    NSAccessibility.post(element: self, notification: .announcementRequested,
                         userInfo: [.announcement: String(localized: "Copied", table: "ClueMac"), .priority: NSAccessibilityPriorityLevel.high.rawValue])
    after(0.08) { self.updateAppearance(highlighted: false) }
    after(0.16) { self.updateAppearance(highlighted: true) }
    after(0.4) {
      root?.cancelTracking()
      self.onActivate?()
      self.copyIconView.image = Self.symbol("doc.on.doc", String(localized: "Copy", table: "ClueMac"))
      self.isConfirming = false
    }
  }

  /// Runs while the menu is tracking too.
  private func after(_ delay: TimeInterval, _ work: @escaping () -> Void) {
    RunLoop.main.add(Timer(timeInterval: delay, repeats: false) { _ in work() }, forMode: .common)
  }

  private static func symbol(_ name: String, _ label: String) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: label)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .regular))
  }

  private var isHighlightedRow = false

  override func draw(_ dirtyRect: NSRect) {
    if isHighlightedRow { MenuRowMetrics.drawHighlight(in: bounds) }
  }

  private func updateAppearance(highlighted: Bool) {
    isHighlightedRow = highlighted
    needsDisplay = true
    if highlighted {
      titleField.textColor = .white
      iconView.contentTintColor = .white
      copyIconView.contentTintColor = NSColor.white.withAlphaComponent(0.85)
    } else {
      titleField.textColor = .labelColor
      iconView.contentTintColor = tint
      copyIconView.contentTintColor = .tertiaryLabelColor
    }
  }

  private func copyToClipboard() {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(content, forType: .string)
  }
}
