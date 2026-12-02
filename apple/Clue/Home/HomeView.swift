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
    private var activeCategory: String? {
        counts.contains { $0.category == selectedCategory } ? selectedCategory : nil
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            content
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .create: NoteScreen(item: nil)
                    case let .detail(note): NoteScreen(item: note)
                    case .archive: ArchiveScreen()
                    case .settings: SettingsScreen()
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
                                .frame(height: max(0, geo.size.height + top + bottom - maxExtent - (bottom + 120)))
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
                            .padding(.bottom, bottom + 120)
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

                VStack { Spacer(); bottomBar(bottom: bottom) }
                    .ignoresSafeArea()
            }
        }
        .task(id: QueryKey(userId: model.userId, search: search.trimmingCharacters(in: .whitespacesAndNewlines), category: activeCategory)) {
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

    private var tagsRow: some View {
        HStack(spacing: 0) {
            TagChip(isActive: activeCategory == nil, dark: dark) {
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

    private func bottomBar(bottom: CGFloat) -> some View {
        HStack(spacing: 16) {
            searchBar
            PrimaryButton(action: { model.path.append(.create) }) {
                AddRoundedGlyph().fill(.white).frame(width: 36, height: 36)
            }
            .frame(width: 64, height: 64)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, bottom + 20)
        .background(
            LinearGradient(
                stops: [
                    .init(color: dark ? .black(0) : .white(0), location: 0),
                    .init(color: dark ? .black(0.9) : .white(0.95), location: 0.7),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
        )
    }

    private var searchBar: some View {
        let showCancel = searchFocused || !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 0) {
            ClueIcon.line("search").icon(24, dark ? .white(0.38) : Palette.charcoal500)
                .onTapGesture { searchFocused = true }
            TextField("", text: $search, prompt: Text("Search things")
                .font(.nunito(16, 500))
                .foregroundStyle(dark ? Color.white(0.38) : Palette.charcoal500))
                .font(.nunito(16, 500))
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
        .background {
            let shape = Capsule()
            ZStack {
                GlassCard(dark: dark, radius: 32,
                          fill: dark ? Palette.darkCard : .white(searchFocused ? 0.94 : 0.9))
                shape.strokeBorder(dark ? Color.white(0.08) : .white(0.96), lineWidth: 1)
            }
            .clipShape(shape)
            .searchShadow()
        }
        .animation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18), value: searchFocused)
    }

    // MARK: Data

    private func observeNotes() async {
        let userId = model.userId
        let term = search
        let category = activeCategory
        do {
            for try await page in model.store.observe({ db in
                try Item.notePage(userId: userId, search: term, category: category, limit: 500).fetchAll(db)
            }) {
                notes = page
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

    private func copy(_ note: Item) {
        UIPasteboard.general.string = note.content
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
            .background {
                Capsule()
                    .fill(isActive ? Palette.primaryOcean : (dark ? Palette.darkCard : Palette.charcoal50))
                    .overlay(Capsule().strokeBorder(
                        isActive ? Color(argb: 0x331A1A1A) : (dark ? Color.white(0.08) : Color(argb: 0x1F1A1A1A)),
                        lineWidth: 1))
            }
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
            .padding(.trailing, 20)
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
    }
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
                .simultaneousGesture(swipe)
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
        .background(GlassCard(dark: dark, radius: 16,
                              fill: dark && !archived ? Color(argb: 0xFF2C2C2E) : nil,
                              edge: dark && !archived ? .white(0.42) : nil))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame = $0 }
        .onTapGesture(perform: onTap)
        .onLongPressGesture { onLongPress(CGPoint(x: cardFrame.midX, y: cardFrame.midY)) }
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

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) || dragStart != nil else { return }
                if dragStart == nil {
                    dragStart = progress
                    hapticFired = progress >= 0.92
                }
                let next = min(max(dragStart! - value.translation.width / Self.extent, 0), 1.22)
                progress = next
                if !hapticFired, next >= 0.92 {
                    hapticFired = true
                    Haptics.medium()
                }
            }
            .onEnded { value in
                guard dragStart != nil else { return }
                dragStart = nil
                let velocity = -value.velocity.width / Self.extent
                let open = progress > 0.38 || velocity > 1.6
                if open, !hapticFired { Haptics.medium() }
                onOpenChanged(open)
                withAnimation(Self.spring) { progress = open ? 1 : 0 }
            }
    }
}

struct SwipeDeleteButton: View {
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        ZStack {
            shape.fill(Palette.coral)
            shape.fill(LinearGradient(stops: [.init(color: .white(0.25), location: 0), .init(color: .white(0), location: 0.5)],
                                      startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(stops: [.init(color: .black(0.08), location: 0), .init(color: .black(0), location: 0.225)],
                                      startPoint: .bottom, endPoint: .top))
            shape.stroke(Color.white(0.6), lineWidth: 1).offset(x: -1, y: -1).blur(radius: 0.8)
            shape.stroke(Color.white(0.6), lineWidth: 1).offset(x: 1, y: 1).blur(radius: 0.8)
            ClueIcon.line("swipe-delete-bin").icon(24, .white)
        }
        .clipShape(shape)
        .frame(width: NoteRow.actionWidth)
        .hairlineShadow()
        .contentShape(shape)
        .onTapGesture(perform: action)
    }
}

struct SwipeArchiveButton: View {
    var dark: Bool
    var iconName = "archive"
    var action: () -> Void

    var body: some View {
        ClueIcon.line(iconName).icon(24, dark ? .white : Palette.charcoal900)
            .frame(width: NoteRow.actionWidth)
            .frame(maxHeight: .infinity)
            .background(SecondarySurface(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .onTapGesture(perform: action)
    }
}
