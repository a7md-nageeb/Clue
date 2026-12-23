// A menu row drawn by us: the "All clues" groups and Quit Clue. AppKit keeps
// a wide gap before its own submenu arrow and key equivalent, so these rows
// draw their own, with the count 6 pt from the chevron and ⌘Q lined up with
// the chevrons and the clue rows' copy icons.
import AppKit

final class MenuBarLabelRowView: NSView {
  /// Clicking runs this and closes the menu. Nil for a row that opens a
  /// submenu, which AppKit opens on hover.
  var onClick: (() -> Void)?

  private let icon: NSImage?
  private let title: String
  private let titleColor: NSColor
  private let detail: String?
  private let hasChevron: Bool

  static let height = MenuRowMetrics.height

  init(icon: NSImage?, title: String, titleColor: NSColor = .labelColor, detail: String?, hasChevron: Bool) {
    self.icon = icon
    self.title = title
    self.titleColor = titleColor
    self.detail = detail
    self.hasChevron = hasChevron
    super.init(frame: NSRect(x: 0, y: 0, width: 240, height: Self.height))
    // AppKit widens the row to the menu, so every row's right edge matches.
    autoresizingMask = [.width]
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func updateWidth(_ width: CGFloat) {
    let target = max(width, 200)
    if abs(frame.width - target) > 0.5 { setFrameSize(NSSize(width: target, height: Self.height)) }
  }

  private var isHighlighted: Bool { enclosingMenuItem?.isHighlighted ?? false }

  override func draw(_ dirtyRect: NSRect) {
    let highlighted = isHighlighted
    if highlighted { MenuRowMetrics.drawHighlight(in: bounds) }
    let font = NSFont.menuFont(ofSize: 0)
    var x = MenuBarItemRowView.titleInset

    if let icon {
      let rect = NSRect(x: x, y: (bounds.height - 16) / 2, width: 16, height: 16)
      Self.draw(icon, in: rect, color: highlighted ? .white : .labelColor)
      x += 16 + 8
    }

    // Right side first, so the title knows where to stop. The chevron,
    // ⌘Q and the clue rows' copy icons all end at the same inset.
    var right = bounds.width - MenuRowMetrics.inset
    if hasChevron, let chevron = Self.chevron {
      let size = chevron.size
      let rect = NSRect(x: right - size.width, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
      Self.draw(chevron, in: rect, color: highlighted ? .white : .secondaryLabelColor)
      right = rect.minX - 6
    }
    if let detail {
      let attributes: [NSAttributedString.Key: Any] = [
        .font: hasChevron ? NSFont.monospacedDigitSystemFont(ofSize: font.pointSize - 1, weight: .regular) : font,
        .foregroundColor: highlighted ? NSColor.white.withAlphaComponent(0.85) : NSColor.tertiaryLabelColor,
      ]
      let text = detail as NSString
      let size = text.size(withAttributes: attributes)
      text.draw(at: NSPoint(x: right - size.width, y: (bounds.height - size.height) / 2), withAttributes: attributes)
      right -= size.width + 12
    }

    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: highlighted ? NSColor.white : titleColor, .paragraphStyle: paragraph,
    ]
    let height = (title as NSString).size(withAttributes: attributes).height
    (title as NSString).draw(
      in: NSRect(x: x, y: (bounds.height - height) / 2, width: max(0, right - x), height: height),
      withAttributes: attributes
    )
  }

  override func mouseUp(with event: NSEvent) {
    guard let onClick else { return super.mouseUp(with: event) }
    enclosingMenuItem?.menu?.cancelTracking()
    onClick()
  }

  /// Thin and grey, like the menu's own submenu arrow.
  private static let chevron = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
    .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .regular))

  /// `image` as a stencil, filled with `color`.
  private static func draw(_ image: NSImage, in rect: NSRect, color: NSColor) {
    let tinted = NSImage(size: rect.size, flipped: false) { bounds in
      image.draw(in: bounds)
      color.set()
      bounds.fill(using: .sourceAtop)
      return true
    }
    tinted.draw(in: rect)
  }
}
