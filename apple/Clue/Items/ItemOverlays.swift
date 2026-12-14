// The note more menu and the delete confirmation sheet. Both sit above the navigation stack.
import ClueKit
import SwiftUI

struct MoreMenuRequest: Identifiable {
    let id = UUID()
    var item: Item
    /// Global frame of what opened the menu: the pressed card or the ⋯
    /// button. It stays sharp over the blur and the menu opens just under it.
    var source: CGRect
    var sourceRadius: CGFloat = 16
    /// A copy of the pressed card, drawn lifted (a little larger, with a
    /// soft shadow) over the frosted page. Without one, the page is cut
    /// open around the source instead.
    var lifted: AnyView?
    /// Lines the menu up with the source's right edge (the ⋯ button)
    /// rather than its left (a card).
    var alignTrailing = false
    var onPinnedChanged: ((Bool) -> Void)?
    /// The detail screen follows a color picked here.
    var onColorChanged: ((IconColor) -> Void)?
}

/// Our own menu, laid out like Apple's: colors, then Share, Pin Clue and
/// Archive, then Delete in red, with a separator band between the groups.
/// It opens 4 pt under what opened it, or above when there's no room.
struct MoreMenuOverlay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var layoutDirection
    static let width: CGFloat = 250
    static let gap: CGFloat = 4
    @State private var menuHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if let request = model.menuRequest {
                    FocusBackdrop(hole: request.lifted == nil ? request.source : nil, cornerRadius: request.sourceRadius)
                        .transition(.opacity)
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.menuRequest = nil }
                }
                if let request = model.menuRequest, let lifted = request.lifted {
                    LiftedCard(content: lifted, dark: scheme == .dark)
                        .frame(width: request.source.width, height: request.source.height)
                        .position(x: request.source.midX, y: request.source.midY)
                        .environment(\.layoutDirection, layoutDirection)
                        .allowsHitTesting(false)
                        .transition(.asymmetric(insertion: .identity, removal: .opacity))
                        .id(request.id)
                }
                if let request = model.menuRequest {
                    let origin = position(request, in: geo)
                    let below = origin.y >= request.source.maxY
                    menu(request)
                        .environment(\.layoutDirection, layoutDirection)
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
        // Placed from screen positions, which run left to right even in
        // Arabic; the menu's own contents follow the page (set above).
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
        .animation(MenuMotion.shared.animation, value: model.menuRequest?.id)
    }

    /// Under the source, lined up with its leading edge (or trailing, for ⋯), and
    /// above it when the menu wouldn't fit below.
    private func position(_ request: MoreMenuRequest, in geo: GeometryProxy) -> CGPoint {
        let size = geo.size
        let source = request.source
        let x = alignsRight(request) ? source.maxX - Self.width : source.minX
        let clampedX = min(max(x, 16), size.width - Self.width - 16)
        let bottomLimit = size.height - geo.safeAreaInsets.bottom - 16
        let fitsBelow = source.maxY + Self.gap + menuHeight <= bottomLimit
        let y = fitsBelow ? source.maxY + Self.gap : max(source.minY - Self.gap - menuHeight, geo.safeAreaInsets.top + 8)
        return CGPoint(x: clampedX, y: y)
    }

    /// Lines up with the source's leading edge, or its trailing edge for ⋯:
    /// in Arabic those are the right and left edges.
    private func alignsRight(_ request: MoreMenuRequest) -> Bool {
        request.alignTrailing != (layoutDirection == .rightToLeft)
    }

    /// The menu grows from its edge nearest the source.
    private func growPoint(_ request: MoreMenuRequest, origin: CGPoint, below: Bool, in size: CGSize) -> UnitPoint {
        guard size.width > 0, size.height > 0 else { return .top }
        let x = alignsRight(request) ? origin.x + Self.width : origin.x + 24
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
                share(title: item.title, content: item.content)
            }
            if !archived {
                // Line thumbtack to pin; the filled one shows it's pinned.
                MenuRow(icon: item.isPinned ? "item/thumbtack" : "thumbtack",
                        label: item.isPinned ? "Unpin Clue" : "Pin Clue") {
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
        // A pressed row's highlight stays inside the rounded corners.
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .glassRect(22)
    }

    private func share(title: String, content: String) {
        let text = [title, content]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        guard !text.isEmpty else {
            model.toasts.show(String(localized: "Nothing to share!"), isSuccess: false)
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
    /// Nil for a row with no icon (the filter menu's unticked sorts). A bare
    /// name is a line icon; "item/…" draws from the filled item set.
    var icon: String?
    var label: LocalizedStringResource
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
                if let icon {
                    // A bare name is a line icon; a path ("item/…") picks another set.
                    (icon.contains("/") ? Image(icon) : ClueIcon.line(icon)).icon(20, iconColor ?? ink.opacity(0.7))
                }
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
                (preview.isEmpty ? Text("Untitled") : Text(verbatim: preview))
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

// MARK: Bottom sheet

extension View {
    /// The app's bottom sheet, as in the delete confirmation: a light scrim
    /// (tapping it closes), then a glass panel with 28pt top corners that
    /// slides up from the bottom.
    func clueBottomSheet<Sheet: View>(
        isPresented: Binding<Bool>,
        backdrop: AnyView? = nil,
        @ViewBuilder content: @escaping () -> Sheet
    ) -> some View {
        overlay { ClueBottomSheet(isPresented: isPresented, backdrop: backdrop, content: content) }
    }
}

private struct ClueBottomSheet<Sheet: View>: View {
    @Binding var isPresented: Bool
    /// Drawn over the glass and under the content, filling the whole panel.
    var backdrop: AnyView?
    @ViewBuilder var content: () -> Sheet
    /// How far the panel is dragged down; let go far or fast enough and it closes.
    @State private var drag: CGFloat = 0
    @State private var panelHeight: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if isPresented {
                    Color(argb: 0x1F1A1A1A)
                        .opacity(1 - min(drag / panelHeight, 1))
                        .contentShape(Rectangle())
                        .onTapGesture { isPresented = false }
                        .transition(.opacity)
                }
                if isPresented {
                    panel(bottomInset: geo.safeAreaInsets.bottom)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = max($0, 1) }
                        .offset(y: drag)
                        .gesture(dragToClose)
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container)
        }
        .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.28), value: isPresented)
        .onChange(of: isPresented) { _, shown in if shown { drag = 0 } }
    }

    private var dragToClose: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let y = value.translation.height
                // Down follows the finger; up only gives a little.
                drag = y > 0 ? y : -sqrt(-y) * 2
            }
            .onEnded { value in
                let y = value.translation.height
                let flung = value.predictedEndTranslation.height - y > 160
                if y > min(120, panelHeight * 0.3) || (flung && y > 0) {
                    isPresented = false
                } else {
                    withAnimation(.spring(duration: 0.3, bounce: 0.15)) { drag = 0 }
                }
            }
    }

    private func panel(bottomInset: CGFloat) -> some View {
        content()
            .padding(EdgeInsets(top: 28, leading: 16, bottom: max(48, 16 + bottomInset), trailing: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { SheetHandle().padding(.top, 10) }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let backdrop {
                    backdrop.clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
                }
            }
            .clueGlass(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
            #if os(macOS)
            .frame(maxWidth: 480)
            #endif
    }
}

/// The small grab handle at the top of a bottom sheet: swipe down to close.
struct SheetHandle: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Capsule()
            .fill(scheme == .dark ? Color.white(0.18) : Palette.ocean900.opacity(0.12))
            .frame(width: 48, height: 5)
            .accessibilityHidden(true)
    }
}

/// The top of a bottom sheet, as in the unsaved-changes one: a washed icon
/// circle and a close button, then the title and a line under it. With no
/// icon, the title sits on its own. The sheet closes by swiping down, so
/// there's no close button.
struct ClueSheetHeader: View {
    var icon: String?
    var title: LocalizedStringKey
    var message: LocalizedStringKey

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let textColor = dark ? Color.white : Palette.ocean900
        let titleText = Text(title)
            .font(.nunito(18, 800))
            .tracking(-0.25)
            .lineHeight(26 / 18, size: 18)
            .foregroundStyle(textColor)
        VStack(alignment: .leading, spacing: 0) {
            if let icon {
                HStack(alignment: .top) {
                    ZStack {
                        Circle().fill(dark ? Palette.primaryOcean.opacity(0.16) : Palette.ocean50)
                        Circle().stroke(Color.white(dark ? 0.25 : 0.6), lineWidth: 1).blur(radius: 1).clipShape(Circle())
                        ClueIcon.line(icon).icon(24, Palette.primaryOcean)
                    }
                    .frame(width: 48, height: 48)
                    Spacer()
                }
                titleText.padding(.top, 12)
            } else {
                titleText
            }
            Text(message)
                .font(.nunito(18, 500))
                .tracking(-0.25)
                .lineHeight(26 / 18, size: 18)
                .foregroundStyle(textColor)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The pressed card, raised over the frosted page while its menu is open:
/// it grows a touch and casts a soft, layered shadow, then settles back.
private struct LiftedCard: View {
    var content: AnyView
    var dark: Bool
    @State private var raised = false

    var body: some View {
        content
            .scaleEffect(raised ? 1.03 : 1)
            .shadow(color: .black.opacity(raised ? (dark ? 0.35 : 0.10) : 0), radius: raised ? 4 : 0, y: raised ? 2 : 0)
            .shadow(color: .black.opacity(raised ? (dark ? 0.45 : 0.16) : 0), radius: raised ? 22 : 0, y: raised ? 12 : 0)
            .onAppear {
                withAnimation(.spring(duration: 0.35, bounce: 0.25)) { raised = true }
            }
    }
}
