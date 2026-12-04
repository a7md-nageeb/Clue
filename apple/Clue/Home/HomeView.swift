// The notes list, matching lib/features/items/views/home_screen.dart.
import ClueKit
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    @State private var notes: [Item] = []
    @State private var counts: [CategoryCount] = []
    @State private var search = ""
    @State private var selectedCategory: String?
    @State private var openSwipeId: String?
    @State private var scrollOffset: CGFloat = 0
    @State private var pageKey = 0
    @FocusState private var searchFocused: Bool

    private var dark: Bool { scheme == .dark }
    private var totalCount: Int { counts.reduce(0) { $0 + $1.count } }
    private var hasTags: Bool { totalCount > 0 }
    private var searchTerm: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The chip filter. A search always looks through every note, so the
    /// chips show All while there is text in the search bar.
    private var activeCategory: String? {
        guard searchTerm.isEmpty else { return nil }
        return counts.contains { $0.category == selectedCategory } ? selectedCategory : nil
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            content
                .hiddenNavigationBar()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .create: NoteScreen(item: nil)
                    case let .detail(note): NoteScreen(item: note)
                    case .archive: ArchiveScreen()
                    case .settings: SettingsScreen()
                    case .backup: BackupScreen()
                    case let .share(content, title): NoteScreen(item: nil, initialContent: content, initialTitle: title, initialIcon: "note")
                    }
                }
        }
    }

    private var content: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let bottom = geo.safeAreaInsets.bottom
            let maxExtent = top + 104 + (hasTags ? 52 : 0)
            let minExtent = hasTags ? top + 68 : 0

            ZStack(alignment: .top) {
                Palette.background(dark).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: maxExtent)
                        if notes.isEmpty {
                            emptyState
                                .frame(height: max(0, geo.size.height + top + bottom - maxExtent - (Self.barInset + 64 + 32)))
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(notes) { note in
                                    NoteRow(
                                        note: note,
                                        dark: dark,
                                        textSizeIndex: model.noteTextSizeIndex,
                                        pageKey: pageKey,
                                        isOpen: openSwipeId == note.id,
                                        onOpenChanged: { open in
                                            openSwipeId = open ? note.id : (openSwipeId == note.id ? nil : openSwipeId)
                                        },
                                        onTap: {
                                            if openSwipeId == note.id { openSwipeId = nil } else { model.path.append(.detail(note)) }
                                        },
                                        onLongPress: { center in
                                            openSwipeId = nil
                                            Haptics.medium()
                                            model.menuRequest = MoreMenuRequest(item: note, anchor: center, placement: .atPointer)
                                        },
                                        onCopy: { copy(note) },
                                        onArchive: { Task { await model.toggleArchived(note) } },
                                        onDelete: { model.requestDelete(note) }
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 6)
                            .padding(.bottom, Self.barInset + 64 + 32)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                    scrollOffset = y
                }
                .refreshable { await model.engine.sync() }
                .ignoresSafeArea()

                header(top: top, maxExtent: maxExtent, minExtent: minExtent)

                VStack(spacing: 0) { Spacer(); bottomBar }
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .task(id: QueryKey(userId: model.userId, search: searchTerm, category: activeCategory)) {
            openSwipeId = nil
            pageKey += 1
            await observeNotes()
        }
        .task(id: model.userId) { await observeCounts() }
    }

    // MARK: Header (_TopNavDelegate)

    @ViewBuilder
    private func header(top: CGFloat, maxExtent: CGFloat, minExtent: CGFloat) -> some View {
        let shrink = max(0, scrollOffset)
        let maxShrink = maxExtent - minExtent
        let progress = maxShrink > 0 ? min(max(shrink / maxShrink, 0), 1) : 0
        let height = max(minExtent, maxExtent - shrink)
        let logoOpacity = min(max(1 - progress * 2, 0), 1)
        let dividerProgress = progress < 0.08 ? 0 : progress

        ZStack(alignment: .top) {
            if hasTags {
                ZStack {
                    if progress > 0 {
                        Rectangle().fill(.ultraThinMaterial)
                    }
                    LinearGradient(
                        colors: [dark ? .black(0.8 * progress) : .white(0.8 * progress), .clear],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Palette.charcoal200.opacity(dark ? 0.2 * dividerProgress : dividerProgress))
                        .frame(height: 0.5)
                }
            }

            logoRow
                .padding(.horizontal, 20)
                .offset(y: top + 16 - shrink)
                .opacity(logoOpacity)
                .frame(maxHeight: .infinity, alignment: .top)

            if hasTags {
                tagsRow
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 20)
            }
        }
        .frame(height: height)
        .clipped()
        .ignoresSafeArea(edges: .top)
    }

    private var logoRow: some View {
        HStack {
            Image("clue_logo")
                .resizable()
                .scaledToFit()
                .frame(height: 48)
            Spacer()
            GlassEffectContainer(spacing: 12) {
              HStack(spacing: 12) {
                SecondaryButton(action: { model.path.append(.archive) }) {
                    ClueIcon.line("archive").icon(24, dark ? .white : Palette.charcoal900)
                }
                .frame(width: 48, height: 48)
                SecondaryButton(action: { model.path.append(.settings) }) {
                    ClueIcon.line("gear").icon(24, dark ? .white : Palette.charcoal900)
                }
                .frame(width: 48, height: 48)
              }
            }
        }
    }

    private var tagsRow: some View {
        HStack(spacing: 0) {
            TagChip(isActive: activeCategory == nil, dark: dark) {
                clearSearchForChip()
                selectedCategory = nil
            } label: { active in
                HStack(spacing: 4) {
                    Text("All")
                        .font(.nunito(16, 700))
                        .foregroundStyle(active ? .white : (dark ? .white(0.7) : Palette.charcoal900))
                    Text("\(totalCount)")
                        .font(.nunito(16))
                        .foregroundStyle(active ? Palette.ocean100 : (dark ? .white(0.38) : Palette.charcoal600))
                }
            }
            .padding(.leading, 20)

            Rectangle()
                .fill(dark ? Color.white(0.12) : Color(argb: 0x1F1A1A1A))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 12)

            TagScroller(counts: counts, selected: activeCategory, dark: dark) { category in
                clearSearchForChip()
                selectedCategory = activeCategory == category ? nil : category
            }
        }
        .frame(height: 32)
    }

    // MARK: Empty state

    private var emptyState: some View {
        let searching = !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(spacing: 0) {
            Image("empty_note_blue").resizable().frame(width: 64, height: 72)
            Text(searching ? "No matching things" : "Nothing is here")
                .font(.nunito(18, 700))
                .tracking(-0.045)
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .padding(.top, 16)
            Text(searching ? "Try a different search" : "Add your first note")
                .font(.nunito(16))
                .foregroundStyle(dark ? .white(0.6) : Palette.ocean900.opacity(0.6))
                .padding(.top, 12)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Bottom bar

    /// The gap between the bar and the screen's sides and bottom edge, like the Home Screen dock.
    static let barInset: CGFloat = 28

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 16) {
          HStack(spacing: 16) {
            searchBar
            PrimaryButton(action: { model.path.append(.create) }) {
                AddRoundedGlyph().fill(.white).frame(width: 36, height: 36)
            }
            .frame(width: 64, height: 64)
          }
        }
        .padding(.horizontal, Self.barInset)
        .padding(.top, 40)
        .padding(.bottom, Self.barInset)
        .background(alignment: .bottom) { bottomFade }
    }

    /// Notes blur and fade into the background as they pass under the bar.
    private var bottomFade: some View {
        let background = Palette.background(dark)
        return ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.55),
                ], startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [
                .init(color: background.opacity(0), location: 0),
                .init(color: background.opacity(0.7), location: 0.5),
                .init(color: background.opacity(0.95), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var searchBar: some View {
        let showCancel = searchFocused || !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 0) {
            ClueIcon.line("search").icon(24, dark ? .white(0.38) : Palette.charcoal500)
                .onTapGesture { searchFocused = true }
            TextField("", text: $search, prompt: Text("Search things")
                .font(.nunito(18, 500))
                .foregroundStyle(dark ? Color.white(0.38) : Palette.charcoal500))
                .font(.nunito(18, 500))
                .foregroundStyle(dark ? .white : Palette.charcoal900)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .padding(.leading, 8)
            if showCancel {
                ClueIcon.solid("x-circle").icon(20, dark ? .white(0.38) : Palette.charcoal400)
                    .padding(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 4))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        search = ""
                        searchFocused = false
                    }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(height: 64)
        .glassCapsule()
        .animation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18), value: searchFocused)
    }

    // MARK: Data

    private func observeNotes() async {
        let userId = model.userId
        let term = searchTerm
        let category = activeCategory
        do {
            for try await page in model.store.observe({ db in
                // Searching reads every active note and ranks them with FuzzySearch.
                try Item.notePage(userId: userId, category: category, limit: term.isEmpty ? 500 : 100_000).fetchAll(db)
            }) {
                notes = FuzzySearch.filter(page, query: term)
            }
        } catch {}
    }

    private func observeCounts() async {
        let userId = model.userId
        do {
            for try await value in model.store.observe({ db in try Item.categoryCounts(db, userId: userId) }) {
                counts = value
            }
        } catch {}
    }

    /// Picking a chip while searching ends the search, so the chip shows its notes.
    private func clearSearchForChip() {
        guard !searchTerm.isEmpty else { return }
        search = ""
        searchFocused = false
    }

    private func copy(_ note: Item) {
        Clipboard.copy(note.content)
        Haptics.copySuccess()
        let preview = note.content.count > 25 ? "\(note.content.prefix(25))..." : note.content
        model.toasts.show("Copied: \(preview)")
    }

    private struct QueryKey: Equatable {
        var userId: String?
        var search: String
        var category: String?
    }
}

// MARK: Tag chips

struct TagChip<Label: View>: View {
    var isActive: Bool
    var dark: Bool
    var action: () -> Void
    @ViewBuilder var label: (Bool) -> Label

    var body: some View {
        label(isActive)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .glassCapsule(tint: isActive ? Palette.primaryOcean : nil)
            .contentShape(Capsule())
            .onTapGesture(perform: action)
            .animation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18), value: isActive)
    }
}

/// The horizontally scrolling category chips, fading in at the left edge
/// once scrolled.
struct TagScroller: View {
    var counts: [CategoryCount]
    var selected: String?
    var dark: Bool
    var onSelect: (String) -> Void
    @State private var offset: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(counts, id: \.category) { entry in
                    TagChip(isActive: selected == entry.category, dark: dark) {
                        onSelect(entry.category)
                    } label: { active in
                        HStack(spacing: 4) {
                            ClueIcon.item(entry.category)
                                .icon(20, active ? .white : (dark ? .white(0.7) : Palette.charcoal900))
                            Text("\(entry.count)")
                                .font(.nunito(16))
                                .foregroundStyle(active ? Palette.ocean100 : (dark ? .white(0.38) : Palette.charcoal600))
                        }
                    }
                }
            }
            .padding(.leading, Self.overflow)
            .padding(.trailing, 20)
            .padding(.vertical, Self.overflow)
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in offset = max(0, x) }
        .mask {
            GeometryReader { geo in
                let strength = min(max(offset / 24, 0), 1)
                let fadeEnd = geo.size.width > 0 ? min(24 / geo.size.width, 1) : 1
                LinearGradient(
                    stops: [.init(color: .white(1 - strength), location: 0), .init(color: .white, location: fadeEnd)],
                    startPoint: .leading, endPoint: .trailing
                )
            }
        }
        // The scroller is taller and starts further left than the row it
        // sits in, so a chip that grows when pressed isn't clipped.
        .padding(.vertical, -Self.overflow)
        .padding(.leading, -Self.overflow)
    }

    private static let overflow: CGFloat = 12
}

// MARK: Note card with swipe actions (swipe_to_delete.dart)

struct NoteRow: View {
    var note: Item
    var dark: Bool
    var textSizeIndex: Int
    var pageKey: Int
    var isOpen: Bool
    var onOpenChanged: (Bool) -> Void
    var onTap: () -> Void
    var onLongPress: (CGPoint) -> Void
    var onCopy: () -> Void
    var onArchive: () -> Void
    var onDelete: () -> Void
    /// The archive screen's cards have no copy button and use the plain
    /// glass fill, and swipe shows "inbox" to move a note back.
    var archived = false

    static let gap: CGFloat = 8
    static let actionWidth: CGFloat = 72
    static let extent = gap + actionWidth + gap + actionWidth
    private static let spring = Animation.interpolatingSpring(mass: 0.72, stiffness: 210, damping: 16)

    @State private var progress: CGFloat = 0
    @State private var dragStart: CGFloat?
    @State private var hapticFired = false
    @State private var appeared = false
    @State private var cardFrame: CGRect = .zero
    @State private var pressed = false
    @State private var pressTask: Task<Void, Never>?

    var body: some View {
        let appear = min(max(progress, 0), 1)
        ZStack(alignment: .trailing) {
            if progress > 0.001 {
                HStack(spacing: Self.gap) {
                    SwipeArchiveButton(dark: dark, iconName: archived ? "inbox" : "archive") {
                        Haptics.medium()
                        onOpenChanged(false)
                        onArchive()
                    }
                    SwipeDeleteButton {
                        Haptics.medium()
                        onOpenChanged(false)
                        onDelete()
                    }
                }
                .opacity(appear)
                .scaleEffect(0.5 + 0.5 * appear, anchor: .trailing)
                .allowsHitTesting(appear >= 0.85)
            }

            card
                .offset(x: -Self.extent * progress)
                #if canImport(UIKit)
                .gesture(HorizontalPan(onChanged: dragChanged, onEnded: dragEnded))
                #else
                .simultaneousGesture(swipe)
                #endif
        }
        .opacity(appeared ? 1 : 0.92)
        .offset(y: appeared ? 0 : 3)
        .onAppear { animateIn() }
        .onChange(of: pageKey) { appeared = false; animateIn() }
        .onChange(of: isOpen) { _, open in
            withAnimation(Self.spring) { progress = open ? 1 : 0 }
        }
    }

    private func animateIn() {
        withAnimation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18)) { appeared = true }
    }

    private var card: some View {
        let hasTitle = !note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let text = (hasTitle ? note.title : note.content).trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 12) {
            ClueIcon.item(note.icon).icon(20, dark ? .white(0.7) : Palette.primaryOcean)
            Text(text)
                .font(.nunito(NoteTextSizes.scaled(from: 16, textSizeIndex), hasTitle ? 700 : 400))
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !archived {
                ClueIcon.line("copy").icon(20, dark ? .white(0.38) : Palette.charcoal500)
                    .padding(2)
            }
        }
        .padding(12)
        .glassRect(16)
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.white.opacity(pressed ? (dark ? 0.08 : 0.35) : 0))
                .allowsHitTesting(false)
        }
        .scaleEffect(pressed ? 1.015 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame = $0 }
        .onTapGesture(perform: onTap)
        .onLongPressGesture(minimumDuration: 0.5) {
            setPressed(false)
            onLongPress(CGPoint(x: cardFrame.midX, y: cardFrame.midY))
        } onPressingChanged: { pressingChanged($0) }
        .overlay(alignment: .topTrailing) {
            if !archived { copyHitArea }
        }
    }

    private var copyHitArea: some View {
        Color.clear
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .onTapGesture(perform: onCopy)
        }

    private func dragChanged(_ translation: CGFloat) {
        if dragStart == nil {
            dragStart = progress
            hapticFired = progress >= 0.92
            setPressed(false)
        }
        let next = min(max(dragStart! - translation / Self.extent, 0), 1.22)
        progress = next
        if !hapticFired, next >= 0.92 {
            hapticFired = true
            Haptics.medium()
        }
    }

    private func dragEnded(_ translation: CGFloat, _ velocityX: CGFloat) {
        guard dragStart != nil else { return }
        dragStart = nil
        let velocity = -velocityX / Self.extent
        let open = progress > 0.38 || velocity > 1.6
        if open, !hapticFired { Haptics.medium() }
        onOpenChanged(open)
        withAnimation(Self.spring) { progress = open ? 1 : 0 }
    }

    /// The Mac's pointer drag; a mouse doesn't fight the scroll view.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) || dragStart != nil else { return }
                dragChanged(value.translation.width)
            }
            .onEnded { value in dragEnded(value.translation.width, value.velocity.width) }
    }

    /// Lights the card up only once the finger has rested on it briefly, so
    /// a scroll that starts on a card never makes it glow.
    private func pressingChanged(_ pressing: Bool) {
        pressTask?.cancel()
        guard pressing else { setPressed(false); return }
        pressTask = Task {
            try? await Task.sleep(for: .milliseconds(100))
            if !Task.isCancelled { setPressed(true) }
        }
    }

    private func setPressed(_ value: Bool) {
        guard pressed != value else { return }
        withAnimation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18)) { pressed = value }
    }
}

struct SwipeDeleteButton: View {
    var action: () -> Void

    var body: some View {
        PrimaryButton(color: Palette.coral, radius: 16, action: action) {
            ClueIcon.line("swipe-delete-bin").icon(24, .white)
        }
        .frame(width: NoteRow.actionWidth)
    }
}

struct SwipeArchiveButton: View {
    var dark: Bool
    var iconName = "archive"
    var action: () -> Void

    var body: some View {
        SecondaryButton(radius: 16, action: action) {
            ClueIcon.line(iconName).icon(24, dark ? .white : Palette.charcoal900)
        }
        .frame(width: NoteRow.actionWidth)
        .frame(maxHeight: .infinity)
    }
}
