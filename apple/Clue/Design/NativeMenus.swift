// Apple's own menus for iPhone and Mac: the note card's context menu (the
// card lifts, the page blurs and the menu grows out of it in Liquid Glass),
// the note page's ⋯ menu and the chips' color filter. Colors are a native
// palette row. Android draws its own menus instead.
import ClueKit
import SwiftUI

/// A note's menu items: colors, Share, Move to Top, Archive and Delete.
/// Used by the card's context menu and the note page's ⋯ menu.
struct NoteMenuItems: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var item: Item
    /// The note page passes its unsaved text so Share uses it.
    var titleOverride: String? = nil
    var contentOverride: String? = nil
    var onPinnedChanged: ((Bool) -> Void)? = nil
    /// The note page follows a color picked here.
    var onColorChanged: ((IconColor) -> Void)? = nil

    var body: some View {
        let archived = item.archivedAt != nil
        // Default isn't a choice: nothing is ringed, and tapping the ringed
        // color again goes back to it.
        ControlGroup {
            ForEach(IconColor.choices) { color in
                Button {
                    pick(color == item.color ? .grey : color)
                } label: {
                    Label { Text(color.name) } icon: {
                        ColorSwatch.image(color, dark: scheme == .dark, selected: color == item.color)
                    }
                }
            }
        }
        .controlGroupStyle(.palette)

        Section {
            Button {
                share()
            } label: {
                Label { Text("Share") } icon: { ClueIcon.line("arrow-from-bracket-up") }
            }
            if !archived {
                Button {
                    let next = !item.isPinned
                    onPinnedChanged?(next)
                    Task { if !(await model.setPinned(item, next)) { onPinnedChanged?(item.isPinned) } }
                } label: {
                    Label { Text(item.isPinned ? "Remove from Top" : "Move to Top") } icon: {
                        ClueIcon.line(item.isPinned ? "arrow-from-line-down" : "arrow-to-line-up")
                    }
                }
            }
            Button {
                Task { await model.toggleArchived(item) }
            } label: {
                Label { Text(archived ? "Unarchive" : "Archive") } icon: { ClueIcon.line(archived ? "inbox" : "archive") }
            }
        }

        Section {
            Button(role: .destructive) {
                model.requestDelete(item)
            } label: {
                Label { Text("Delete") } icon: { ClueIcon.line("bin") }
            }
        }
    }

    private func pick(_ color: IconColor) {
        guard color != item.color else { return }
        onColorChanged?(color)
        Task { if !(await model.setIconColor(item, color)) { onColorChanged?(item.color) } }
    }

    private func share() {
        let text = [titleOverride ?? item.title, contentOverride ?? item.content]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        guard !text.isEmpty else {
            model.toasts.show("Nothing to share!", isSuccess: false)
            return
        }
        // Waits for the menu to finish closing before the share sheet opens.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { presentShareSheet(text) }
    }
}

/// A chip's "Filter by color" items: All, then each color, as a palette row.
struct ColorFilterMenuItems: View {
    @Environment(\.colorScheme) private var scheme
    var selected: IconColor?
    var onPick: (IconColor?) -> Void

    var body: some View {
        Section("Filter by color") {
            Picker("Filter by color", selection: Binding(get: { selected }, set: { onPick($0) })) {
                Label { Text("All colors") } icon: { ColorSwatch.allImage(dark: scheme == .dark) }
                    .tag(IconColor?.none)
                ForEach(IconColor.choices) { color in
                    Label { Text(color.name) } icon: { ColorSwatch.image(color, dark: scheme == .dark) }
                        .tag(IconColor?.some(color))
                }
            }
            .pickerStyle(.palette)
        }
    }
}

/// Menus draw images as given rather than tinting them, so each color is
/// drawn as a filled circle in that color.
enum ColorSwatch {
    private static let size: CGFloat = 20

    /// `selected` marks the picked one with a small x: tapping it again
    /// clears it back to Default.
    static func image(_ color: IconColor, dark: Bool, selected: Bool = false) -> Image {
        render(dark: dark) { rect, ctx in
            ctx.setFillColor(PlatformColor(Palette.iconColor(color, dark: dark)).cgColor)
            ctx.fillEllipse(in: rect.insetBy(dx: 1, dy: 1))
            guard selected else { return }
            let x = rect.insetBy(dx: rect.width * 0.34, dy: rect.height * 0.34)
            ctx.setStrokeColor(PlatformColor(ClearMark.color(on: color, dark: dark)).cgColor)
            ctx.setLineWidth(2)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: x.minX, y: x.minY)); ctx.addLine(to: CGPoint(x: x.maxX, y: x.maxY))
            ctx.move(to: CGPoint(x: x.maxX, y: x.minY)); ctx.addLine(to: CGPoint(x: x.minX, y: x.maxY))
            ctx.strokePath()
        }
    }

    /// "All": an empty ring, like the color filter's tile.
    static func allImage(dark: Bool) -> Image {
        render(dark: dark) { rect, ctx in
            ctx.setStrokeColor(PlatformColor(dark ? Color.white(0.38) : Palette.charcoal300).cgColor)
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: rect.insetBy(dx: 2, dy: 2))
        }
    }

    private static func render(dark: Bool, _ draw: @escaping (CGRect, CGContext) -> Void) -> Image {
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        #if canImport(UIKit)
        let image = UIGraphicsImageRenderer(size: rect.size).image { draw(rect, $0.cgContext) }
        return Image(uiImage: image.withRenderingMode(.alwaysOriginal))
        #else
        let image = NSImage(size: rect.size, flipped: false) { rect in
            if let ctx = NSGraphicsContext.current?.cgContext { draw(rect, ctx) }
            return true
        }
        image.isTemplate = false
        return Image(nsImage: image)
        #endif
    }
}

extension View {
    /// The shape the context menu lifts on iPhone; the Mac has no lift.
    func contextMenuShape(_ shape: some Shape) -> some View {
        #if os(iOS)
        contentShape(.contextMenuPreview, shape)
        #else
        self
        #endif
    }
}

#if canImport(UIKit)
private typealias PlatformColor = UIColor
#else
private typealias PlatformColor = NSColor
#endif
