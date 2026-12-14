import ClueKit
import SwiftUI

/// "Edit order", in the app's bottom sheet: the icon tabs as a vertical list
/// to drag into order by the grip on the left. Save keeps the order; Cancel
/// or closing leaves it as it was.
struct ChipOrderSheet: View {
    var counts: [CategoryCount]
    var onSave: ([String]) -> Void
    var onClose: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var order: [CategoryCount] = []
    @State private var names: [String: [String]] = [:]
    @State private var dragging: String?
    /// How far the dragged row is from its slot.
    @State private var dragOffset: CGFloat = 0
    /// The finger's travel already used up by swaps.
    @State private var dragBase: CGFloat = 0

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.ocean900 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }

    /// The list scrolls once it's taller than this.
    private static let maxListHeight: CGFloat = 360

    var body: some View {
        let listHeight = CGFloat(order.count) * Self.step - Self.spacing + 8
        VStack(spacing: 0) {
            ClueSheetHeader(
                icon: nil,
                title: "Edit order",
                message: "Drag the tabs into the order you like."
            )

            ScrollView {
                VStack(spacing: Self.spacing) {
                    ForEach(Array(order.enumerated()), id: \.element.category) { index, entry in
                        row(entry, index: index)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(height: max(0, min(listHeight, Self.maxListHeight)))
            .scrollDisabled(dragging != nil || listHeight <= Self.maxListHeight)
            .padding(.top, 20)

            HStack(spacing: 12) {
                SecondaryButton(action: onClose) {
                    Text("Cancel").font(.nunito(16, 700)).foregroundStyle(text)
                }
                .frame(height: 48)
                PrimaryButton(action: { onSave(order.map(\.category)) }) {
                    Text("Save order").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                }
                .frame(height: 48)
            }
            .padding(.top, 20)
        }
        .task {
            order = counts
            let owner = model.userId
            names = (try? await model.store.writer.read { db in
                try Item.clueNamesByCategory(db, userId: owner)
            }) ?? [:]
        }
    }

    private static let rowHeight: CGFloat = 48
    private static let spacing: CGFloat = 8
    private static var step: CGFloat { rowHeight + spacing }

    /// Grip, then the tab as a bigger copy of its home chip. The grip drags
    /// the row.
    private func row(_ entry: CategoryCount, index: Int) -> some View {
        let id = entry.category
        let isDragged = dragging == id
        return HStack(spacing: 8) {
            ClueIcon.line("grip-vertical")
                .icon(20, dark ? .white(0.38) : Palette.charcoal300)
                .frame(width: 28, height: Self.rowHeight)
                .contentShape(Rectangle())
                .gesture(dragGesture(id))
            // The home tab itself, drawn bigger, so it reads as the tab row's order.
            HStack(spacing: 6) {
                ClueIcon.item(id)
                    .icon(24, dark ? .white(0.7) : Palette.charcoal900)
                Text("\(entry.count)")
                    .font(.nunito(18))
                    .foregroundStyle(dark ? .white(0.38) : Palette.charcoal600)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(ClueSheen(shape: Capsule(), tint: nil))
            .background(Capsule().fill(.regularMaterial))
            .scaleEffect(isDragged ? 1.06 : 1)
            Spacer(minLength: 0)
        }
        .offset(y: isDragged ? dragOffset : 0)
        .zIndex(isDragged ? 1 : 0)
        .animation(.snappy(duration: 0.2), value: isDragged)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(index + 1). \(names[id]?.first ?? id)")
        .accessibilityActions {
            if index > 0 {
                Button("Move up") { withAnimation(.snappy) { order.swapAt(index, index - 1) } }
            }
            if index < order.count - 1 {
                Button("Move down") { withAnimation(.snappy) { order.swapAt(index, index + 1) } }
            }
        }
    }

    /// Follows the finger; once it passes half a row the row swaps with its
    /// neighbor, so the others slide out of the way as it goes.
    private func dragGesture(_ id: String) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if dragging == nil {
                    dragging = id
                    dragBase = 0
                    Haptics.dragStart()
                }
                guard dragging == id, var index = order.firstIndex(where: { $0.category == id }) else { return }
                var offset = value.translation.height - dragBase
                while offset > Self.step / 2, index < order.count - 1 {
                    withAnimation(.snappy(duration: 0.2)) { order.swapAt(index, index + 1) }
                    index += 1
                    dragBase += Self.step
                    offset -= Self.step
                    Haptics.dragMove()
                }
                while offset < -Self.step / 2, index > 0 {
                    withAnimation(.snappy(duration: 0.2)) { order.swapAt(index, index - 1) }
                    index -= 1
                    dragBase -= Self.step
                    offset += Self.step
                    Haptics.dragMove()
                }
                dragOffset = offset
            }
            .onEnded { _ in
                if dragging != nil { Haptics.dragDrop() }
                withAnimation(.snappy(duration: 0.25)) {
                    dragging = nil
                    dragOffset = 0
                }
            }
    }
}
