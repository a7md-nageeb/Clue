// The note more menu (item_more_menu.dart) and the delete confirmation
// sheet (delete_item_sheet.dart). Both sit above the navigation stack.
import ClueKit
import SwiftUI

struct MoreMenuRequest: Identifiable {
    let id = UUID()
    var item: Item
    /// Global frame of what opened the menu: the pressed card or the ⋯
    /// button. It stays sharp over the blur and the menu opens just under it.
    var source: CGRect
    var sourceRadius: CGFloat = 16
    /// Lines the menu up with the source's right edge (the ⋯ button)
    /// rather than its left (a card).
    var alignTrailing = false
    /// The detail screen passes its unsaved text so Share uses it.
    var titleOverride: String?
    var contentOverride: String?
    var onPinnedChanged: ((Bool) -> Void)?
    /// The detail screen follows a color picked here.
    var onColorChanged: ((IconColor) -> Void)?
}

/// Our own menu, laid out like Apple's: colors, then Share, Move to Top and
/// Archive, then Delete in red, with a separator band between the groups.
/// It opens 4 pt under what opened it, or above when there's no room.
struct MoreMenuOverlay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    static let width: CGFloat = 250
    static let gap: CGFloat = 4
    @State private var menuHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if let request = model.menuRequest {
                    FocusBackdrop(hole: request.source, cornerRadius: request.sourceRadius)
                        .transition(.opacity)
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.menuRequest = nil }
                }
                if let request = model.menuRequest {
                    let origin = position(request, in: geo)
                    let below = origin.y >= request.source.maxY
                    menu(request)
                        .frame(width: Self.width)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { menuHeight = $0 }
                        .offset(x: origin.x, y: origin.y)
                        // Full size, so the menu grows from its point on screen.
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .transition(.menuMotion(anchor: growPoint(request, origin: origin, below: below, in: geo.size)))
                        .id(request.id)
                }
            }
        }
        .ignoresSafeArea()
        .animation(MenuMotion.shared.animation, value: model.menuRequest?.id)
    }

    /// Under the source, lined up with its left edge (or right, for ⋯), and
    /// above it when the menu wouldn't fit below.
    private func position(_ request: MoreMenuRequest, in geo: GeometryProxy) -> CGPoint {
        let size = geo.size
        let source = request.source
        let x = request.alignTrailing ? source.maxX - Self.width : source.minX
        let clampedX = min(max(x, 16), size.width - Self.width - 16)
        let bottomLimit = size.height - geo.safeAreaInsets.bottom - 16
        let fitsBelow = source.maxY + Self.gap + menuHeight <= bottomLimit
        let y = fitsBelow ? source.maxY + Self.gap : max(source.minY - Self.gap - menuHeight, geo.safeAreaInsets.top + 8)
        return CGPoint(x: clampedX, y: y)
    }

    /// The menu grows from its edge nearest the source.
    private func growPoint(_ request: MoreMenuRequest, origin: CGPoint, below: Bool, in size: CGSize) -> UnitPoint {
        guard size.width > 0, size.height > 0 else { return .top }
        let x = request.alignTrailing ? origin.x + Self.width : origin.x + 24
        let y = below ? origin.y : origin.y + menuHeight
        return UnitPoint(x: x / size.width, y: y / size.height)
    }

    private func menu(_ request: MoreMenuRequest) -> some View {
        let item = request.item
        let archived = item.archivedAt != nil
        let dark = scheme == .dark
        return VStack(spacing: 0) {
            // Recolors at once, then closes. Tapping the picked color again goes back to Default.
            IconColorDots(selected: item.color, dark: dark, dotSize: 24, nameSize: 10) { color in
                model.menuRequest = nil
                request.onColorChanged?(color)
                Task {
                    if !(await model.setIconColor(item, color)) { request.onColorChanged?(item.color) }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 12)
            .padding(.bottom, 10)
            MenuGroupSeparator()
            MenuRow(icon: "arrow-from-bracket-up", label: "Share") {
                model.menuRequest = nil
                share(title: request.titleOverride ?? item.title, content: request.contentOverride ?? item.content)
            }
            if !archived {
                MenuRow(icon: item.isPinned ? "arrow-from-line-down" : "arrow-to-line-up",
                        label: item.isPinned ? "Remove from Top" : "Move to Top") {
                    model.menuRequest = nil
                    let next = !item.isPinned
                    request.onPinnedChanged?(next)
                    Task {
                        if !(await model.setPinned(item, next)) { request.onPinnedChanged?(item.isPinned) }
                    }
                }
            }
            MenuRow(icon: archived ? "inbox" : "archive", label: archived ? "Unarchive" : "Archive") {
                model.menuRequest = nil
                Task { await model.toggleArchived(item) }
            }
            MenuGroupSeparator()
            MenuRow(icon: "bin", label: "Delete", color: Palette.deleteRed) {
                model.requestDelete(item)
            }
        }
        .glassRect(22)
    }

    private func share(title: String, content: String) {
        let text = [title, content]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        guard !text.isEmpty else {
            model.toasts.show("Nothing to share!", isSuccess: false)
            return
        }
        presentShareSheet(text)
    }
}

/// A hairline between a menu's groups, inset from both edges.
struct MenuGroupSeparator: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    var body: some View {
        Rectangle()
            .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.1))
            .frame(height: 1 / displayScale)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
    }
}

/// A menu row like Apple's: the label on the left, the icon on the right.
struct MenuRow: View {
    /// Nil for a row with no icon (the filter menu's unticked sorts).
    var icon: String?
    var label: String
    /// Nil uses the menu's ink: ocean on light, white on dark.
    var color: Color? = nil
    /// Nil draws the icon a touch lighter than the label.
    var iconColor: Color? = nil
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = color ?? (scheme == .dark ? Color.white : Palette.ocean900)
        Button(action: action) {
            HStack(spacing: 12) {
                Text(label)
                    .font(.nunito(17, 600))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // A touch lighter than the label.
                if let icon { ClueIcon.line(icon).icon(20, iconColor ?? ink.opacity(0.7)) }
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowPressStyle())
    }
}

/// Rows light up while pressed, like Apple's.
struct MenuRowPressStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background((scheme == .dark ? Color.white : Color.black).opacity(configuration.isPressed ? 0.08 : 0))
    }
}

// MARK: Delete confirmation

struct DeleteSheetOverlay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if model.deleteRequest != nil {
                    Color(argb: 0x1F1A1A1A)
                        .contentShape(Rectangle())
                        .onTapGesture { model.deleteRequest = nil }
                        .transition(.opacity)
                }
                if let item = model.deleteRequest {
                    sheet(item, dark: dark, bottomInset: geo.safeAreaInsets.bottom)
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
        }
        .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.28), value: model.deleteRequest?.id)
    }

    private func sheet(_ item: Item, dark: Bool, bottomInset: CGFloat) -> some View {
        let hasTitle = !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let preview = (hasTitle ? item.title : item.content).trimmingCharacters(in: .whitespacesAndNewlines)
        let textColor = dark ? Color.white : Palette.ocean900
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)

        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Circle().fill(dark ? Palette.coral.opacity(0.16) : Palette.coral50)
                Circle().stroke(Color.white(dark ? 0.25 : 0.6), lineWidth: 1).blur(radius: 1).clipShape(Circle())
                ClueIcon.line("bin").icon(24, Palette.coral)
            }
            .frame(width: 48, height: 48)

            Text("Delete Item")
                .font(.nunito(18, 800))
                .tracking(-0.25)
                .lineHeight(26 / 18, size: 18)
                .foregroundStyle(textColor)
                .padding(.top, 12)
            Text("Are you sure you want to delete this item?")
                .font(.nunito(18, 500))
                .tracking(-0.25)
                .lineHeight(26 / 18, size: 18)
                .foregroundStyle(textColor)
                .padding(.top, 4)

            HStack(spacing: 12) {
                ClueIcon.item(item.icon).icon(20, Palette.iconColor(item.color, dark: dark))
                Text(preview.isEmpty ? "Untitled" : preview)
                    .font(.nunito(16, hasTitle ? 700 : 400))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 24)
            .padding(12)
            .background(GlassCard(radius: 16))
            .padding(.top, 24)

            HStack(spacing: 12) {
                SecondaryButton(action: { model.deleteRequest = nil }) {
                    Text("Cancel").font(.nunito(16, 700)).foregroundStyle(textColor)
                }
                .frame(height: 48)
                PrimaryButton(color: Palette.coral, action: {
                    model.deleteRequest = nil
                    Task { await model.delete(item) }
                }) {
                    Text("Delete").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                }
                .frame(height: 48)
            }
            .padding(.top, 24)
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: max(48, 16 + bottomInset), trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .clueGlass(shape)
    }
}
