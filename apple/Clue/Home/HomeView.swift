// The notes list.
import ClueKit
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var notes: [Item] = []
    /// The first notes have been read, so an empty list really is empty
    /// (not "Nothing is here" flashing before the notes arrive).
    @State private var notesLoaded = false
    /// A pull to refresh is loading; the header logo breathes meanwhile.
    @State private var refreshing = false
    /// A finger is on the list. The refresh starts mid-pull, but the logo waits for the release.
    @State private var listHeld = false
    @State private var counts: [CategoryCount] = []
    @State private var search = ""
    @State private var selectedCategory: String?
    /// The icon chips are jiggling, ready to be dragged into a new order.
    @State private var arrangingChips = false
    /// The tab order when arranging started, for Cancel.
    @State private var orderBeforeArranging: [String] = []
    /// The color filter, set by long pressing a chip. It belongs to the
    /// picked chip (All included), so picking another chip clears it.
    @State private var selectedColor: IconColor?
    /// The home space's origin on screen, to place the color popover's backdrop hole.
    @State private var homeOrigin: CGPoint = .zero
    /// The chip whose color popover is open: its category (nil for All) and frame.
    @State private var colorPopover: (category: String?, frame: CGRect)?
    /// The list's order, kept between launches.
    @AppStorage("clue.home.sort") private var sortRaw = NoteSort.newest.rawValue
    /// The filter & sort menu, opened from the search bar's filter button.
    @State private var filterMenuOpen = false
    /// The search bar's frame in the home space, to open the menu above it.
    @State private var searchBarFrame: CGRect = .zero
    @State private var openSwipeId: String?
    @State private var scrollOffset: CGFloat = 0
    /// How far the list is pulled down to refresh; the logo winds back over the same distance.
    private static let refreshPull: CGFloat = 60

    /// This pull already refreshed; set again only once the finger lifts.
    @State private var pullRefreshed = false

    private func refresh() {
        pullRefreshed = true
        refreshing = true
        // A firm tap the moment the pull is far enough.
        Haptics.threshold()
        Task { await sync() }
    }

    private func sync() async {
        refreshing = true
        await model.engine.sync()
        refreshing = false
    }
    @State private var pageKey = 0
    /// True while a fresh list (launch, or a new tab, color or sort) staggers in.
    @State private var staggerActive = true
    /// Bumped when a fresh list arrives; rebuilds the rows so they rise in again.
    @State private var listGeneration = 0
    /// The tab, color and sort the list last staggered for. Typing a search
    /// doesn't restagger, so results don't jump with every key.
    @State private var staggeredKey: QueryKey?
    /// Holds the first card back a moment, so the launch stagger plays as
    /// the splash clears rather than under it.
    @State private var staggerLead: Double = 0
    private let splash = SplashState.shared
    @FocusState private var searchFocused: Bool

    private var dark: Bool { scheme == .dark }
    private var totalCount: Int { counts.reduce(0) { $0 + $1.count } }
    private var hasTags: Bool { totalCount > 0 }
    private var searchTerm: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The chip filter. A search always looks through every note, so the
    /// chips show All while there is text in the search bar.
    /// The icon a new note from the + button starts with; nil for other ways in (widgets).
    @State private var createIcon: String?
    /// The + button a new note grows out of, while that note is open.
    @State private var createSource: String?
    /// Where each + button sits in the page stack (the Mac's expand).
    @State private var createFrames: [String: CGRect] = [:]
    /// The new clue whose card has risen in (see `heldNewNote`).
    @State private var revealedNewNote: String?
    /// Cards removed while a page covered home (see `showRemovals`).
    @State private var leavingNotes: [LeavingNote] = []
    @Namespace private var createNamespace
    private static let pageStackSpace = "pageStack"

    private var activeCategory: String? {
        guard searchTerm.isEmpty else { return nil }
        return counts.contains { $0.category == selectedCategory } ? selectedCategory : nil
    }

    /// Like the chips, the color filter is off while searching.
    private var activeColor: IconColor? { searchTerm.isEmpty ? selectedColor : nil }

    private var sort: NoteSort { NoteSort(rawValue: sortRaw) ?? .newest }
    /// A color filter is on. The sort is a lasting preference, not a filter.
    private var filtersOn: Bool { activeColor != nil }

    /// A new note from + takes the chip's icon, and the color filter or else the chip's color.
    @State private var createColor: IconColor = .grey

    var body: some View {
        @Bindable var model = model
        #if os(iOS)
        // iOS pushes pages in from the right and back out, natively.
        NavigationStack(path: $model.path) {
            content
                .onChange(of: model.path.isEmpty) { _, empty in
                    guard empty else { return }
                    createIcon = nil
                    revealNewNote()
                    releaseLeavingNotes()
                    // A card that never arrives (another tab, say) isn't held for good.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { revealNewNote(animated: false) }
                    // After the note has zoomed back into its button.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if model.path.isEmpty { createSource = nil } }
                }
                .hiddenNavigationBar()
                .navigationDestination(for: Route.self, destination: destination)
        }
        #else
        // The Mac's NavigationStack only crossfades, so pages get the same
        // move in and move out as iOS from a stack of our own.
        GeometryReader { geo in
            let depth = model.path.count
            // A new note opened from + grows out of it; home stays put under it.
            let expanding = model.path.last == .create ? createSource.flatMap { createFrames[$0] } : nil
            ZStack {
                content
                    .offset(x: depth > 0 && expanding == nil ? -geo.size.width * 0.3 : 0)
                ForEach(Array(model.path.enumerated()), id: \.offset) { index, route in
                    let origin = route == .create ? createSource.flatMap { createFrames[$0] } : nil
                    destination(route)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .shadow(color: .black.opacity(0.12), radius: 12)
                        .offset(x: index < depth - 1 ? -geo.size.width * 0.3 : 0)
                        .transition(origin.map { .expand(from: $0, in: geo.size) } ?? .move(edge: .trailing))
                        .zIndex(Double(index + 1))
                        .environment(\.popPage) { if !model.path.isEmpty { model.path.removeLast() } }
                }
            }
            .animation(expanding != nil || (depth == 0 && createSource != nil)
                       ? ExpandTransition.animation
                       : .timingCurve(0.2, 0.9, 0.3, 1, duration: 0.35), value: depth)
            .coordinateSpace(.named(Self.pageStackSpace))
        }
        // Clip only the sides, for pages sliding in: the page background and
        // the top glow run up under the hidden title bar, so clipping the top
        // too would leave a bare strip behind the window buttons.
        .clipShape(SidesClip())
        .onChange(of: model.path.isEmpty) { _, empty in
            guard empty else { return }
            createIcon = nil
            revealNewNote()
            releaseLeavingNotes()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { revealNewNote(animated: false) }
            // After the note has shrunk back into its button.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if model.path.isEmpty { createSource = nil } }
        }
        #endif
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .create:
            let note = NoteScreen(item: nil, initialIcon: createIcon, initialColor: createColor)
            #if os(iOS)
            // Zooms out of the + button that opened it; back slides out like any page.
            if let createSource {
                note.navigationTransition(.zoom(sourceID: createSource, in: createNamespace))
                    .zoomOpenOnly()
            } else {
                note
            }
            #else
            note
            #endif
        case let .detail(note): NoteScreen(item: note)
        case .archive: ArchiveScreen()
        case .menu: MenuScreen()
        case .settings: SettingsScreen()
        case .backup: BackupScreen()
        case .developerTools: DeveloperToolsScreen()
        case let .share(content, title): NoteScreen(item: nil, initialContent: content, initialTitle: title, initialIcon: "note")
        }
    }

    private var content: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let bottom = geo.safeAreaInsets.bottom
            // Arranging adds the Cancel and Save Changes buttons under the tabs.
            let arrangeExtent: CGFloat = hasTags && arrangingChips ? 44 + 12 : 0
            let maxExtent = top + 104 + (hasTags ? 52 : 0) + arrangeExtent
            let minExtent = hasTags ? top + 68 + arrangeExtent : 0

            ZStack(alignment: .top) {
                Palette.background(dark).ignoresSafeArea()

                ScrollViewReader { listProxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: maxExtent)
                        if notes.isEmpty {
                            // Centred on the whole window, whose height the keyboard,
                            // the bar and the tabs don't change, so it stays put. The
                            // slot fills the rest of the window below the header; its
                            // middle sits half the header below the window's, so the
                            // content moves up by that much.
                            if notesLoaded {
                                emptyState
                                    .offset(y: -maxExtent / 2)
                                    .frame(height: max(0, geo.size.height + top + bottom - maxExtent))
                            }
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(Array(shownNotes.enumerated()), id: \.element.id) { index, note in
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
                                            if arrangingChips { withAnimation(.snappy) { arrangingChips = false } }
                                            else if openSwipeId == note.id { openSwipeId = nil } else { model.path.append(.detail(note)) }
                                        },
                                        onLongPress: { frame in
                                            openSwipeId = nil
                                            Haptics.menuOpen()
                                            model.menuRequest = MoreMenuRequest(
                                                item: note, source: frame,
                                                lifted: AnyView(NoteCardFace(note: note, dark: dark, textSizeIndex: model.noteTextSizeIndex))
                                            )
                                        },
                                        onCopy: { copy(note) },
                                        onArchive: { Task { await model.toggleArchived(note) } },
                                        onDelete: { model.requestDelete(note) },
                                        entranceDelay: note.id == model.newNoteId
                                            ? Self.newNoteLead
                                            : staggerActive && index < 10 ? staggerLead + Double(index) * 0.035 : nil
                                    )
                                    // Leaving: sinks and fades (appearing is NoteRow's own rise).
                                    .transition(.asymmetric(insertion: .identity, removal: .opacity.combined(with: .offset(y: 20))))
                                }
                            }
                            .id(listGeneration)
                            .padding(.horizontal, 20)
                            .padding(.top, 6)
                            .padding(.bottom, Self.barInset + 64 + 32)
                        }
                    }
                }
                .scrollIndicators(.never)
                .scrollDismissesKeyboard(.immediately)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                    scrollOffset = y
                    #if os(iOS)
                    // Our own pull to refresh: the system's needs a much longer pull.
                    if listHeld, -y >= Self.refreshPull, !refreshing, !pullRefreshed { refresh() }
                    #endif
                }
                .onScrollPhaseChange { _, phase in
                    listHeld = phase == .interacting
                    #if os(iOS)
                    // Ready the refresh tap as a drag starts, so it lands on time.
                    if listHeld { Haptics.prepareThreshold() } else { pullRefreshed = false }
                    #endif
                }
                #if os(macOS)
                .refreshable { await sync() }
                #endif
                .ignoresSafeArea()
                // The new clue's card arrives after home is back: rise it in then.
                .onChange(of: heldNewNote.map { id in notes.contains { $0.id == id } } ?? false) { _, has in
                    if has { revealNewNote() }
                }
                // Back on home with a new clue: bring its card into view if needed.
                .onChange(of: heldNewNote) { held, now in
                    guard let id = held, now == nil else { return }
                    withAnimation(Self.newNoteRise) { listProxy.scrollTo(id) }
                }
                }

                header(top: top, maxExtent: maxExtent, minExtent: minExtent)

                VStack(spacing: 0) { Spacer(); bottomBar }
                    .ignoresSafeArea(.container, edges: .bottom)

                if let popover = colorPopover { colorFilterPopover(popover, size: geo.size) }
                if filterMenuOpen { filterMenu(size: geo.size) }
            }
            .coordinateSpace(.named(Self.homeSpace))
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { homeOrigin = $0 }
            .animation(MenuMotion.shared.animation, value: colorPopover?.frame)
            .animation(MenuMotion.shared.animation, value: filterMenuOpen)
        }
        .task(id: QueryKey(userId: model.userId, search: searchTerm, category: activeCategory, color: activeColor, sort: sort)) {
            openSwipeId = nil
            pageKey += 1
            await observeNotes()
        }
        .task(id: model.userId) { await observeCounts() }
        // A cold launch: the list played under the splash, so it plays again
        // as the splash lifts. Rows reset while the splash is still opaque.
        .onChange(of: splash.lifted) { _, lifted in
            guard lifted, !splash.skipped else { return }
            staggerLead = 0.15
            staggerActive = true
            listGeneration += 1
        }
        // The stagger ends once the fresh rows are in, so rows scrolled
        // into view later use the plain fade.
        .task(id: listGeneration) {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { staggerActive = false }
        }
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

            // The top glow sits in the header, over its frosted backing, so it
            // stays in the title bar once scrolled: shorter and fainter there.
            GeometryReader { box in
                let glow = TopGlowTuning.shared.style(dark: dark)
                TopGlow(style: glow, reach: top + glow.depth * (1 - 0.5 * progress), width: box.size.width)
                    .opacity(1 - 0.45 * progress)
            }

            logoRow
                .padding(.horizontal, 20)
                .offset(y: top + 16 - shrink)
                .opacity(logoOpacity)
                .frame(maxHeight: .infinity, alignment: .top)

            if hasTags {
                VStack(spacing: 12) {
                    tagsRow
                    if arrangingChips {
                        arrangeButtons.transition(.opacity.combined(with: .offset(y: -8)))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 20)
            }
        }
        .frame(height: height)
        // Clipped at the top and sides only: without tags the header is
        // shorter than the glow, which flows on down over the page.
        .clipShape(OpenBottom())
        // While arranging, a tap anywhere in the header outside its buttons
        // and tabs ends arranging, keeping the new order.
        .contentShape(Rectangle())
        .gesture(
            TapGesture().onEnded { withAnimation(.snappy) { arrangingChips = false } },
            including: arrangingChips ? .all : .subviews
        )
        .ignoresSafeArea(edges: .top)
    }

    private var logoRow: some View {
        HStack {
            // Still until tapped or pulled. Pulling winds it back (refreshPull reaches
            // the first frame) and holds while the finger stays down. On release
            // the icon breathes while the refresh loads, then the rest plays.
            AnimatedClueLogo(height: 48, intro: false, loading: refreshing, pull: max(0, -scrollOffset) / Self.refreshPull, held: listHeld)
            Spacer()
            GlassEffectContainer(spacing: 12) {
              HStack(spacing: 12) {
                // Account, Archive, Settings, tips and downloads live in the menu.
                SecondaryButton(action: { model.path.append(.menu) }) {
                    ClueIcon.line("menu").icon(24, dark ? .white : Palette.charcoal900)
                }
                .frame(width: 48, height: 48)
                .accessibilityLabel("Menu")
              }
            }
        }
    }

    private var tagsRow: some View {
        HStack(spacing: 0) {
            // While arranging, All stays put, dimmed and off, to show it
            // can't be moved.
            TagChip(
                isActive: activeCategory == nil, dark: dark,
                colorFilter: colorFilter(on: nil),
                onPickColor: { pickColor($0, for: nil) },
                onOpenColorFilter: { openColorPopover(nil, $0) },
                interactive: !arrangingChips
            ) {
                clearSearchForChip()
                // The color filter stays on when switching chips.
                selectedCategory = nil
            } label: { active in
                HStack(spacing: 4) {
                    Text("All")
                        .font(.nunito(16, 700))
                        .foregroundStyle(active ? .white : (dark ? .white(0.7) : Palette.charcoal900))
                    let color = active ? activeColor : nil
                    Text("\(counts.reduce(0) { $0 + $1.count(in: color) })")
                        .font(.nunito(16))
                        .foregroundStyle(active ? Palette.ocean100 : (dark ? .white(0.38) : Palette.charcoal600))
                    if let color { ColorFilterDot(color: color, dark: dark, onActive: active) }
                }
            }
            .opacity(arrangingChips ? 0.4 : 1)
            .disabled(arrangingChips)
            .animation(.snappy, value: arrangingChips)
            .padding(.leading, 20)

            Rectangle()
                .fill(dark ? Color.white(0.12) : Color(argb: 0x1F1A1A1A))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 12)

            TagScroller(
                counts: ChipOrder.apply(model.chipOrder.order, to: counts),
                selected: activeCategory, color: activeColor, dark: dark,
                editing: arrangingChips,
                onStartEditing: {
                    withAnimation(.snappy) { arrangingChips = true }
                },
                onReorder: { model.setChipOrder(visible: $0) },
                onPickColor: { pickColor($0, for: $1) },
                onOpenColorFilter: { openColorPopover($0, $1) }
            ) { category in
                clearSearchForChip()
                #if os(macOS)
                selectedCategory = activeCategory == category ? nil : category
                #else
                // On iPhone tapping the active chip opens its color filter instead.
                selectedCategory = category
                #endif
            }
        }
        .frame(height: 32)
        .onChange(of: searchFocused) { _, focused in
            if focused { withAnimation(.snappy) { arrangingChips = false } }
        }
        .onChange(of: model.path.count) { _, _ in arrangingChips = false }
        // Kept for Cancel, however arranging started (long press or the filter menu).
        .onChange(of: arrangingChips) { _, on in
            if on { orderBeforeArranging = model.chipOrder.order }
        }
    }

    /// Under the tabs while arranging: Cancel puts the order from before
    /// arranging back; Save Changes keeps the new one.
    private var arrangeButtons: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                SecondaryButton(action: {
                    model.restoreChipOrder(orderBeforeArranging)
                    withAnimation(.snappy) { arrangingChips = false }
                }) {
                    Text("Cancel").font(.nunito(16, 700)).foregroundStyle(dark ? .white : Palette.ocean900)
                }
                PrimaryButton(action: {
                    withAnimation(.snappy) { arrangingChips = false }
                }) {
                    Text("Save Changes").font(.nunito(16, 700)).foregroundStyle(.white)
                }
            }
            .frame(height: 44)
        }
        .padding(.horizontal, 20)
    }

    // MARK: Empty state

    private var emptyState: some View {
        let searching = !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(spacing: 0) {
            Image("empty_note_blue").resizable().frame(width: 64, height: 72)
            Text(searching ? "No matching clues" : "Nothing is here")
                .font(.nunito(18, 700))
                .tracking(-0.045)
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .padding(.top, 16)
            Text(searching ? "Try a different search" : "Save something you'll want to find later")
                .font(.nunito(16))
                .multilineTextAlignment(.center)
                .foregroundStyle(dark ? .white(0.6) : Palette.ocean900.opacity(0.6))
                .padding(.top, 12)
            if !searching {
                PrimaryButton(action: { createNote(from: "create.empty") }) {
                    HStack(spacing: 8) {
                        AddRoundedGlyph().fill(.white).frame(width: 24, height: 24)
                        Text("Add your first note").font(.nunito(16, 700)).foregroundStyle(.white)
                    }
                    .padding(.leading, 16).padding(.trailing, 20).padding(.vertical, 12)
                }
                .fixedSize()
                .createSource("create.empty", in: createNamespace, frames: $createFrames, space: Self.pageStackSpace)
                .padding(.top, 24)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Opens a new note. A filter chip picked at the top becomes its icon.
    private func createNote(from source: String) {
        createIcon = activeCategory
        createColor = activeColor ?? counts.first { $0.category == activeCategory }?.color ?? .grey
        createSource = source
        model.newNoteId = nil
        model.path.append(.create)
    }

    /// A clue just made from +: its card stays out of the list while its
    /// page is open, then rises in once home shows again and has the card.
    private var heldNewNote: String? {
        guard let id = model.newNoteId, id != revealedNewNote else { return nil }
        return id
    }

    /// Lets the new clue's card in, as the cards under it slide down.
    private func revealNewNote(animated: Bool = true) {
        guard let id = heldNewNote, model.path.isEmpty else { return }
        if animated {
            guard notes.contains(where: { $0.id == id }) else { return }
            withAnimation(Self.newNoteRise.delay(Self.newNoteLead)) { revealedNewNote = id }
        } else {
            revealedNewNote = id
        }
        // Once it's in, it's an ordinary card again (no rise when scrolled back to).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if model.newNoteId == id { model.newNoteId = nil }
        }
    }
    private var shownNotes: [Item] {
        var list = heldNewNote.map { held in notes.filter { $0.id != held } } ?? notes
        // Cards removed while a page covered home stay until it's back.
        for leaving in leavingNotes.sorted(by: { $0.index < $1.index }) where !list.contains(where: { $0.id == leaving.item.id }) {
            list.insert(leaving.item, at: min(leaving.index, list.count))
        }
        return list
    }

    /// A card removed from the list (deleted, archived): it sinks and fades
    /// out as the cards under it slide up, the new clue's rise in reverse.
    /// While a page covers home, it waits there until home shows again.
    private func showRemovals(from old: [Item], to next: [Item]) {
        let kept = Set(next.map(\.id))
        let removed = old.enumerated()
            .filter { !kept.contains($0.element.id) && $0.element.id != heldNewNote }
            .map { LeavingNote(index: $0.offset, item: $0.element) }
        if removed.isEmpty {
            notes = next
        } else if model.path.isEmpty {
            withAnimation(Self.newNoteRise) { notes = next }
        } else {
            leavingNotes += removed.filter { gone in !leavingNotes.contains { $0.item.id == gone.item.id } }
            notes = next
        }
    }

    private func releaseLeavingNotes() {
        guard !leavingNotes.isEmpty else { return }
        withAnimation(Self.newNoteRise.delay(Self.newNoteLead)) { leavingNotes = [] }
    }

    struct LeavingNote {
        var index: Int
        var item: Item
    }
    /// The new clue rises as the page finishes zooming back into +.
    static let newNoteLead = 0.3
    static let newNoteRise = Animation.timingCurve(0.25, 1, 0.5, 1, duration: 0.5)

    // MARK: Bottom bar

    /// The gap between the bar and the screen's sides and bottom edge, like the Home Screen dock.
    static let barInset: CGFloat = 28

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 16) {
          HStack(spacing: 16) {
            searchBar
            PrimaryButton(action: { createNote(from: "create.bar") }) {
                AddRoundedGlyph().fill(.white).frame(width: 36, height: 36)
            }
            .frame(width: 64, height: 64)
            #if os(macOS)
            .createSource("create.bar", in: createNamespace, frames: $createFrames, space: Self.pageStackSpace)
            #endif
          }
        }
        #if os(iOS)
        // The zoom's source sits over the button but outside the glass
        // container, which hides its children from the zoom (it then grew
        // from the middle of the screen).
        .overlay(alignment: .trailing) {
            Color.clear.frame(width: 64, height: 64)
                .createSource("create.bar", in: createNamespace, frames: $createFrames, space: Self.pageStackSpace)
                .allowsHitTesting(false)
        }
        #endif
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
            ClueIcon.line("magnifying-glass").icon(24, dark ? .white(0.38) : Palette.charcoal500)
                .onTapGesture { searchFocused = true }
            TextField("", text: $search, prompt: Text("Search clues")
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
            } else {
                filterButton
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, showCancel ? 16 : 8)
        .padding(.vertical, 12)
        .frame(height: 64)
        .glassCapsule()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.homeSpace)) } action: { searchBarFrame = $0 }
        .animation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18), value: searchFocused)
    }

    // MARK: Data

    private func observeNotes() async {
        let userId = model.userId
        let term = searchTerm
        let category = activeCategory
        let color = activeColor
        let sort = sort
        let listKey = QueryKey(userId: userId, search: "", category: category, color: color, sort: sort)
        var first = true
        do {
            for try await page in model.store.observe({ db in
                // Searching reads every active note and ranks them with FuzzySearch.
                try Item.notePage(userId: userId, category: category, color: color, sort: sort, limit: term.isEmpty ? 500 : 100_000).fetchAll(db)
            }) {
                if first, staggeredKey == nil, splash.skipped {
                    // A restored window: iOS's screenshot of this list was
                    // just showing, so the list stays put rather than rising in.
                    staggeredKey = listKey
                    staggerActive = false
                } else if first, listKey != staggeredKey {
                    staggeredKey = listKey
                    staggerLead = 0
                    staggerActive = true
                    listGeneration += 1
                }
                let next = FuzzySearch.filter(page, query: term)
                if first {
                    leavingNotes = []
                    notes = next
                    notesLoaded = true
                } else {
                    showRemovals(from: notes, to: next)
                }
                first = false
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
        Haptics.copy()
        Sounds.play(.copy)
        let preview = note.content.count > 25 ? "\(note.content.prefix(25))..." : note.content
        model.toasts.show(String(localized: "Copied: \(preview)"))
    }

    private struct QueryKey: Equatable {
        var userId: String?
        var search: String
        var category: String?
        var color: IconColor?
        var sort: NoteSort
    }

    // MARK: Color filter (long press a chip)

    static let homeSpace = "home"

    /// The color filter on `category`'s chip, or nil.
    private func colorFilter(on category: String?) -> IconColor? {
        category == activeCategory ? activeColor : nil
    }

    /// Applies `color` to the chip; picking its current color, or nil (All), clears it.
    private func pickColor(_ color: IconColor?, for category: String?) {
        let current = colorFilter(on: category)
        clearSearchForChip()
        selectedCategory = category
        selectedColor = current == color ? nil : color
    }

    private func openColorPopover(_ category: String?, _ frame: CGRect) {
        Haptics.menuOpen()
        searchFocused = false
        colorPopover = (category, frame)
    }

    /// The screen dims, and "Filter by color" opens under the pressed chip.
    /// Tapping a color applies it to that chip; All, or the picked one, clears it.
    @ViewBuilder
    private func colorFilterPopover(_ popover: (category: String?, frame: CGRect), size: CGSize) -> some View {
        let current = colorFilter(on: popover.category)
        // The screen's width less the 16 pt margins (capped for wide Mac windows).
        let popoverWidth = max(0, min(size.width - 32, 560))
        let origin = CGPoint(x: min(max(popover.frame.minX, 16), size.width - popoverWidth - 16), y: popover.frame.maxY + 4)
        // Grows from under the pressed chip.
        let grow = UnitPoint(
            x: size.width > 0 ? min(max(popover.frame.midX, origin.x), origin.x + popoverWidth) / size.width : 0.5,
            y: size.height > 0 ? origin.y / size.height : 0
        )
        // The chip stays sharp over the blurred page.
        FocusBackdrop(
            hole: popover.frame.offsetBy(dx: homeOrigin.x, dy: homeOrigin.y),
            cornerRadius: popover.frame.height / 2
        )
        .transition(.opacity)
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .onTapGesture { colorPopover = nil }
        VStack(alignment: .leading, spacing: 12) {
                Text("Filter by color")
                    .font(.nunito(14, 700))
                    .foregroundStyle(dark ? .white(0.6) : Palette.charcoal500)
                    .padding(.horizontal, 4)
                IconColorDots(selected: current, dark: dark, dotSize: 20, onAll: {
                    pickColor(nil, for: popover.category)
                    colorPopover = nil
                }, tiles: true) { color in
                    pickColor(color, for: popover.category)
                    colorPopover = nil
                }
            }
            .padding(12)
            .frame(width: popoverWidth)
            .glassRect(16)
            .environment(\.layoutDirection, layoutDirection)
            // Menus are placed from screen positions, which run left to right
            // even in Arabic: position them left to right, then lay their
            // contents out in the page's own direction.
            .offset(x: origin.x, y: origin.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.menuMotion(anchor: grow))
            .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: Filter & sort (the search bar's filter button)

extension HomeView {
    /// Just the icon when no filter is on; a tinted circle when a color filter is.
    /// The circle stays 40pt, but taps land anywhere from just before it out
    /// to the bar's end, top to bottom, so it's easy to hit.
    fileprivate var filterButton: some View {
        let ink = dark ? Color.white(0.6) : Palette.charcoal500
        return Button(action: openFilterMenu) {
            ClueIcon.line("sliders")
                .icon(22, filtersOn ? Palette.primaryOcean : ink)
                .frame(width: 40, height: 40)
                .background {
                    if filtersOn { Circle().fill(Palette.primaryOcean.opacity(dark ? 0.24 : 0.14)) }
                }
                // Grow the hit area into the bar's own padding (12 above and
                // below, 8 after), then give that room back so nothing moves.
                .padding(EdgeInsets(top: 12, leading: 8, bottom: 12, trailing: 8))
                .contentShape(Rectangle())
                .padding(EdgeInsets(top: -12, leading: -8, bottom: -12, trailing: -8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filter and sort")
        .accessibilityValue([sort.localizedTitle, activeColor?.localizedName].compactMap { $0 }.joined(separator: ", "))
    }

    fileprivate func openFilterMenu() {
        Haptics.selection()
        searchFocused = false
        filterMenuOpen = true
    }

    /// Turns the color filter off; the sort stays as the user set it.
    fileprivate func clearFilters() {
        Haptics.selection()
        selectedColor = nil
    }

    /// The page blurs, the search bar stays sharp, and the menu opens above it,
    /// exactly as wide as the bar: Sort by, Color, Arrange tabs, then Clear
    /// filter.
    @ViewBuilder
    fileprivate func filterMenu(size: CGSize) -> some View {
        let bar = searchBarFrame
        let width = bar.width
        let x = bar.minX
        let grow = UnitPoint(
            x: size.width > 0 ? (bar.maxX - 24) / size.width : 1,
            y: size.height > 0 ? bar.minY / size.height : 1
        )
        FocusBackdrop(hole: bar.offsetBy(dx: homeOrigin.x, dy: homeOrigin.y), cornerRadius: bar.height / 2)
            .transition(.opacity)
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .onTapGesture { filterMenuOpen = false }
        VStack(spacing: 0) {
            menuHeader("Sort by")
            ForEach(NoteSort.allCases) { option in
                MenuRow(icon: option == sort ? "check" : nil, label: option.titleResource, iconColor: Palette.primaryOcean) {
                    sortRaw = option.rawValue
                    filterMenuOpen = false
                }
            }
            MenuGroupSeparator()
            menuHeader("Color")
            // Tapping the picked color again (it shows an x) turns the filter off.
            IconColorDots(selected: activeColor, dark: dark, dotSize: 24, nameSize: 10) { color in
                pickColor(color == .grey ? nil : color, for: activeCategory)
                filterMenuOpen = false
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 10)
            if hasTags {
                MenuGroupSeparator()
                // Starts arranging, like a long press on a tab.
                MenuRow(icon: "arrows-left-right", label: "Arrange icon tabs") {
                    filterMenuOpen = false
                    withAnimation(.snappy) { arrangingChips = true }
                }
            }
            if filtersOn {
                MenuGroupSeparator()
                MenuRow(icon: nil, label: "Clear filter", color: Palette.primaryOcean) {
                    clearFilters()
                    filterMenuOpen = false
                }
            }
        }
        .padding(.vertical, 6)
        .frame(width: width)
        // A pressed row's highlight stays inside the rounded corners.
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .glassRect(22)
        .environment(\.layoutDirection, layoutDirection)
        // Menus are placed from screen positions, which run left to right
        // even in Arabic: position them left to right, then lay their
        // contents out in the page's own direction.
        .padding(.leading, x)
        .padding(.bottom, max(0, size.height - bar.minY + 8))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .transition(.menuMotion(anchor: grow))
        .environment(\.layoutDirection, .leftToRight)
    }

    private func menuHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.nunito(13, 700))
            .foregroundStyle(dark ? .white(0.5) : Palette.charcoal500)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }
}

/// The color filter's dot at the end of a chip.
struct ColorFilterDot: View {
    var color: IconColor
    var dark: Bool
    var onActive: Bool

    var body: some View {
        Circle()
            .fill(Palette.iconColor(color, dark: dark))
            .frame(width: 10, height: 10)
            .overlay(Circle().strokeBorder(.white.opacity(onActive ? 1 : 0), lineWidth: 1.5).padding(-1.5))
            .padding(.leading, 2)
            .accessibilityLabel("\(color.localizedName) only")
    }
}

// MARK: Tag chips

struct TagChip<Label: View>: View {
    var isActive: Bool
    var dark: Bool
    /// The chip's color filter, ticked in the Mac's right-click menu.
    var colorFilter: IconColor? = nil
    /// The Mac's right-click menu picks a color straight away.
    var onPickColor: ((IconColor?) -> Void)? = nil
    /// Tapping the chip while it's active (so a double tap on an inactive one)
    /// or swiping down opens the color filter popover, given the chip's frame in the home screen.
    var onOpenColorFilter: ((CGRect) -> Void)? = nil
    /// Off while the chips are being arranged: taps and the swipe do nothing.
    var interactive = true
    /// The Mac's right-click menu: "Arrange Tabs".
    var onArrange: (() -> Void)? = nil
    var action: () -> Void
    @ViewBuilder var label: (Bool) -> Label

    var body: some View {
        label(isActive)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .modifier(ChipSurface(tint: isActive ? Palette.primaryOcean : nil, glass: interactive))
            .contentShape(Capsule())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(HomeView.homeSpace)) } action: { frame = $0 }
            .onTapGesture {
                guard interactive else { return }
                #if os(macOS)
                action()
                #else
                // Active: open the color filter. Inactive: switch to it, so a
                // quick second tap (a double tap) opens the filter too.
                if isActive, let onOpenColorFilter { onOpenColorFilter(frame) } else { action() }
                #endif
            }
            // Swiping down on a chip opens its color filter too (Developer Tools
            // can turn it off). A UIKit pan that only starts downward, so a
            // sideways swipe still scrolls the chips.
            #if canImport(UIKit)
            .gesture(DownSwipe(
                isEnabled: { interactive && onOpenColorFilter != nil && MenuMotion.shared.swipeForColorFilter },
                onSwipe: { onOpenColorFilter?(frame) }
            ))
            #endif
            #if os(macOS)
            // Right-click: the Mac's own menu with the color filter.
            .contextMenu {
                if let onPickColor { colorMenu(onPickColor) }
                if let onArrange {
                    Divider()
                    Button("Arrange Tabs", action: onArrange)
                }
            }
            #endif
            .animation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18), value: isActive)
    }

    #if os(macOS)
    /// Right-click: "Filter by color" with a colored circle per color, like
    /// Finder tags. The current one is ticked; picking it again clears it.
    @ViewBuilder
    private func colorMenu(_ pick: @escaping (IconColor?) -> Void) -> some View {
        Section("Filter by color") {
            Toggle("All colors", isOn: Binding(get: { colorFilter == nil }, set: { _ in pick(nil) }))
            ForEach(IconColor.choices) { color in
                Toggle(isOn: Binding(get: { colorFilter == color }, set: { _ in pick(color) })) {
                    SwiftUI.Label { Text(color.localizedName) } icon: { Image(nsImage: Self.swatch(color, dark: dark)) }
                }
            }
        }
    }

    /// Menus draw images as given, so the circle is drawn in its color.
    private static func swatch(_ color: IconColor, dark: Bool) -> NSImage {
        let fill = NSColor(Palette.iconColor(color, dark: dark))
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            fill.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
    #endif

    @State private var frame: CGRect = .zero
}

/// A chip's glass. While arranging it's a plain frosted fill with the same
/// sheen instead: Liquid Glass is drawn by its container, so it lags behind a
/// chip that rocks or is lifted and leaves a second outline under it.
private struct ChipSurface: ViewModifier {
    var tint: Color?
    var glass: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if glass {
            // Exactly the usual chip glass. A hidden material layer here (even
            // at opacity 0) draws a frosted band behind the whole masked row.
            content.glassCapsule(tint: tint)
        } else {
            content
                .background(ClueSheen(shape: Capsule(), tint: tint))
                .background(Capsule().fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.regularMaterial)))
        }
    }
}

/// The horizontally scrolling category chips, fading in at the left edge
/// once scrolled. A long press starts arranging them: they jiggle, like the
/// Home Screen's apps, and can be dragged into a new order.
struct TagScroller: View {
    var counts: [CategoryCount]
    var selected: String?
    /// The color filter on the selected chip.
    var color: IconColor?
    var dark: Bool
    /// The chips are being arranged.
    var editing = false
    var onStartEditing: () -> Void = {}
    /// The chips' new order, after a drop or a Move action.
    var onReorder: ([String]) -> Void = { _ in }
    var onPickColor: (IconColor?, String) -> Void
    var onOpenColorFilter: (String, CGRect) -> Void
    var onSelect: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Arabic lays the row out right to left, but the finger's movement is
    /// measured left to right: this turns it into the row's direction.
    @Environment(\.layoutDirection) private var layoutDirection
    private var dragSign: CGFloat { layoutDirection == .rightToLeft ? -1 : 1 }
    @State private var offset: CGFloat = 0
    @State private var contentWidth: CGFloat = 0
    @State private var viewportWidth: CGFloat = 0
    @State private var position = ScrollPosition(edge: .leading)
    /// The order while arranging, ahead of the saved one.
    @State private var order: [String]?
    @State private var widths: [String: CGFloat] = [:]
    @State private var dragging: String?
    /// Where the dragged chip started, in the row, and how far it has moved.
    @State private var dragStartX: CGFloat = 0
    @State private var translation: CGFloat = 0
    /// How far the row scrolled under the dragged chip while it was held at an edge.
    @State private var autoShift: CGFloat = 0
    @State private var autoScroll: Task<Void, Never>?
    /// Once arranging, a short press is enough to pick up a chip; this only
    /// changes between drags, so a drag that starts arranging isn't cut off.
    @State private var quickPress = false

    private static let spacing: CGFloat = 8
    private static let spring = Animation.spring(response: 0.32, dampingFraction: 0.78)

    private var arranged: [CategoryCount] {
        guard let order else { return counts }
        let byId = Dictionary(counts.map { ($0.category, $0) }, uniquingKeysWith: { a, _ in a })
        let listed = Set(order)
        return order.compactMap { byId[$0] } + counts.filter { !listed.contains($0.category) }
    }

    var body: some View {
        let chips = arranged
        ScrollView(.horizontal) {
            // While arranging the glass doesn't blend between chips: rocking
            // and dragging chips would melt into each other.
            GlassEffectContainer(spacing: editing ? 0 : Self.spacing) {
            HStack(spacing: Self.spacing) {
                ForEach(chips, id: \.category) { entry in
                    chip(entry, in: chips)
                }
            }
            .padding(.leading, Self.overflow)
            .padding(.trailing, 20)
            .padding(.vertical, Self.overflow)
            }
        }
        .scrollIndicators(.never)
        .scrollPosition($position)
        // A quick swipe scrolls the row, even while arranging; once a tab is
        // grabbed the row holds still (dragging near an edge scrolls it).
        .scrollDisabled(dragging != nil)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in offset = max(0, x) }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.width } action: { _, w in contentWidth = w }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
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
        .onChange(of: editing) { _, now in
            if now {
                order = counts.map(\.category)
            } else {
                endDrag(commit: dragging != nil)
                order = nil
            }
            if dragging == nil { quickPress = now }
        }
    }

    @ViewBuilder
    private func chip(_ entry: CategoryCount, in chips: [CategoryCount]) -> some View {
        let id = entry.category
        let isDragged = dragging == id
        let index = chips.firstIndex { $0.category == id } ?? 0
        TagChip(isActive: selected == id, dark: dark,
                colorFilter: selected == id ? color : nil,
                onPickColor: { onPickColor($0, id) },
                onOpenColorFilter: { onOpenColorFilter(id, $0) },
                interactive: !editing,
                onArrange: editing ? nil : onStartEditing) {
            onSelect(id)
        } label: { active in
            let filter = active ? color : nil
            HStack(spacing: 4) {
                // While arranging, a soft grip says the tab can be dragged.
                if editing {
                    ClueIcon.line("grip-horizontal")
                        .icon(16, active ? .white(0.6) : (dark ? .white(0.3) : Palette.charcoal300))
                        // Sits closer to the chip's edge than the usual padding.
                        .padding(.leading, -4)
                        .transition(.opacity.combined(with: .scale(scale: 0.6)))
                }
                ClueIcon.item(id)
                    .icon(20, active ? .white : (dark ? .white(0.7) : Palette.charcoal900))
                Text("\(entry.count(in: filter))")
                    .font(.nunito(16))
                    .foregroundStyle(active ? Palette.ocean100 : (dark ? .white(0.38) : Palette.charcoal600))
                if let filter { ColorFilterDot(color: filter, dark: dark, onActive: active) }
            }
        }
        .overlay {
            // Reduce Motion: a dashed outline says "movable" instead of the jiggle.
            if editing && reduceMotion {
                Capsule()
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .foregroundStyle(dark ? Color.white(0.5) : Palette.ocean900.opacity(0.4))
                    .padding(-3)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widths[id] = $0 }
        .modifier(Jiggle(active: editing && !isDragged && !reduceMotion, seed: id))
        .scaleEffect(isDragged ? 1.08 : 1)
        .offset(x: isDragged ? dragStartX + translation + autoShift - slotX(index, in: chips) : 0)
        .zIndex(isDragged ? 1 : 0)
        .transaction { if isDragged { $0.animation = nil } }
        .animation(Self.spring, value: isDragged)
        #if canImport(UIKit)
        // Arranging: a short hold grabs a tab (Developer Tools' Grab hold), as
        // on the iPhone home screen, so a quick swipe still scrolls the row.
        // Otherwise a long hold starts arranging.
        .gesture(HoldDrag(
            hold: quickPress ? MenuMotion.shared.jiggleHold : 0.4,
            onBegan: { if dragging == nil { beginDrag(id, in: chips) } },
            onChanged: { dx in
                guard dragging == id else { return }
                translation = dx * dragSign
                follow(id)
            },
            onEnded: { if dragging == id { endDrag(commit: true) } }
        ))
        #else
        .simultaneousGesture(reorderGesture(id, in: chips))
        #endif
        .accessibilityActions {
            if index > 0 {
                Button("Move left") { move(id, to: index - 1, in: chips) }
            }
            if index < chips.count - 1 {
                Button("Move right") { move(id, to: index + 1, in: chips) }
            }
        }
    }

    // MARK: Arranging

    /// The Mac's hold, then drag (iOS uses HoldDrag). The finger is followed
    /// in global space, so the row scrolling underneath doesn't move it.
    private func reorderGesture(_ id: String, in chips: [CategoryCount]) -> some Gesture {
        // Arranging: a short hold grabs a tab (Developer Tools' Grab hold), as
        // on the iPhone home screen, so a quick swipe still scrolls the row.
        // Otherwise a long hold starts arranging.
        LongPressGesture(minimumDuration: quickPress ? MenuMotion.shared.jiggleHold : 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if dragging == nil { beginDrag(id, in: chips) }
                guard dragging == id, let drag else { return }
                translation = drag.translation.width * dragSign
                follow(id)
            }
            .onEnded { _ in
                if dragging == id { endDrag(commit: true) }
            }
    }

    private func beginDrag(_ id: String, in chips: [CategoryCount]) {
        if !editing {
            order = chips.map(\.category)
            onStartEditing()
        }
        Haptics.dragStart()
        let current = order ?? chips.map(\.category)
        dragStartX = slotX(current.firstIndex(of: id) ?? 0, in: current)
        translation = 0
        autoShift = 0
        dragging = id
    }

    /// Moves the dragged chip to the slot under it, and scrolls when it's held at an edge.
    private func follow(_ id: String) {
        guard var current = order, let from = current.firstIndex(of: id) else { return }
        let width = widths[id] ?? 0
        let center = dragStartX + translation + autoShift + width / 2
        // It goes after each other chip whose middle it has passed, measured
        // as if it were already beside it.
        var x: CGFloat = 0
        var target = 0
        for other in current where other != id {
            let w = widths[other] ?? 0
            if center >= x + w / 2 + (width + Self.spacing) / 2 { target += 1 }
            x += w + Self.spacing
        }
        if target != from {
            current.remove(at: from)
            current.insert(id, at: target)
            withAnimation(Self.spring) { order = current }
            Haptics.dragMove()
        }
        let visible = center + Self.overflow - offset
        let edge: CGFloat = 44
        // Only once the row's size is known, and only when it can scroll.
        let scrollable = viewportWidth > 0 && contentWidth > viewportWidth
        let direction: CGFloat = !scrollable ? 0 : visible < edge ? -1 : (visible > viewportWidth - edge ? 1 : 0)
        if direction == 0 {
            autoScroll?.cancel()
            autoScroll = nil
        } else if autoScroll == nil {
            autoScroll = Task { @MainActor in
                while !Task.isCancelled, dragging == id {
                    let maxOffset = max(0, contentWidth - viewportWidth)
                    let next = min(max(offset + direction * 5, 0), maxOffset)
                    let step = next - offset
                    if step == 0 { break }
                    position.scrollTo(x: next)
                    offset = next
                    autoShift += step
                    follow(id)
                    try? await Task.sleep(for: .milliseconds(16))
                }
                autoScroll = nil
            }
        }
    }

    private func endDrag(commit: Bool) {
        autoScroll?.cancel()
        autoScroll = nil
        guard dragging != nil else { return }
        withAnimation(Self.spring) {
            dragging = nil
            translation = 0
            autoShift = 0
        }
        quickPress = editing
        Haptics.dragDrop()
        if commit, let order { onReorder(order) }
    }

    /// VoiceOver's Move left / Move right.
    private func move(_ id: String, to target: Int, in chips: [CategoryCount]) {
        var current = order ?? chips.map(\.category)
        guard let from = current.firstIndex(of: id) else { return }
        current.remove(at: from)
        current.insert(id, at: min(max(target, 0), current.count))
        if order != nil { withAnimation(Self.spring) { order = current } }
        onReorder(current)
    }

    /// Where the chip at `index` sits in the row.
    private func slotX(_ index: Int, in chips: [CategoryCount]) -> CGFloat {
        slotX(index, in: chips.map(\.category))
    }

    private func slotX(_ index: Int, in ids: [String]) -> CGFloat {
        ids.prefix(index).reduce(0) { $0 + (widths[$1] ?? 0) + Self.spacing }
    }

    private static let overflow: CGFloat = 12
}

/// The home screen jiggle, scaled to our chips. iOS rocks each icon about
/// ±2° on a ~0.28 s cycle and, on a separate ~0.36 s cycle, bobs it up and
/// down, each icon with its own slightly different timing. Two motions at
/// different rates are what make it a wobble rather than a vibration.
/// Scaled down: a chip is about 32 pt tall and 70 pt wide against a 60 pt
/// icon, so ±1.6° moves its ends about as far as an icon's corners move, and
/// the bob is ±0.6 pt. All of it is tuned in Developer Tools (MenuMotion).
struct Jiggle: ViewModifier {
    var active: Bool
    var seed: String

    @ViewBuilder
    func body(content: Content) -> some View {
        // Off, the chip is left alone: endless phase animators around every
        // chip pull its glass out of the row's GlassEffectContainer, which
        // then draws a frosted band behind the whole row.
        if active { jiggling(content) } else { content }
    }

    private func jiggling(_ content: Content) -> some View {
        let motion = MenuMotion.shared
        let hash = UInt64(bitPattern: Int64(seed.hashValue))
        // Each chip's own offset, from -1 to 1, times the variance.
        let rockShift = (Double(hash % 51) - 25) / 25 * motion.jiggleVariance
        let bounceShift = (Double((hash >> 8) % 51) - 25) / 25 * motion.jiggleVariance
        let rock = max(0.04, motion.jiggleRock + rockShift)
        let bounce = max(0.04, motion.jiggleBounce + bounceShift)
        let side: Double = (hash >> 16) % 2 == 0 ? 1 : -1
        let angle = motion.jiggleAngle
        let bob = motion.jiggleBob
        return PhaseAnimator([side, -side]) { lean in
            PhaseAnimator([-side, side]) { lift in
                content
                    .rotationEffect(.degrees(lean * angle))
                    .offset(y: lift * bob)
            } animation: { _ in .easeInOut(duration: bounce) }
        } animation: { _ in .easeInOut(duration: rock) }
    }
}

// MARK: Note card with swipe actions

struct NoteRow: View {
    /// Arabic: the actions sit on the left, so the card opens with a swipe
    /// to the right. The finger is measured left to right; this flips it.
    @Environment(\.layoutDirection) private var layoutDirection
    private var swipeSign: CGFloat { layoutDirection == .rightToLeft ? -1 : 1 }
    var note: Item
    var dark: Bool
    var textSizeIndex: Int
    var pageKey: Int
    var isOpen: Bool
    var onOpenChanged: (Bool) -> Void
    var onTap: () -> Void
    /// iPhone: long press opens our more menu under the card, given its global frame.
    var onLongPress: (CGRect) -> Void
    var onCopy: () -> Void
    var onArchive: () -> Void
    var onDelete: () -> Void
    /// The archive screen's cards have no copy button and use the plain
    /// glass fill, and swipe shows "inbox" to move a note back.
    var archived = false
    /// Launch only: the row rises in after this delay, so the list staggers.
    var entranceDelay: Double? = nil

    static let gap: CGFloat = 8
    static let actionWidth: CGFloat = 72
    static let extent = gap + actionWidth + gap + actionWidth
    private static let spring = Animation.interpolatingSpring(mass: 0.72, stiffness: 210, damping: 16)

    @State private var progress: CGFloat = 0
    @State private var dragStart: CGFloat?
    @State private var hapticFired = false
    @State private var appeared = false
    @State private var cardFrame: CGRect = .zero
    /// Just copied: a check stands in for the copy icon for a moment.
    @State private var copied = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let appear = min(max(progress, 0), 1)
        ZStack(alignment: .trailing) {
            if progress > 0.001 {
                HStack(spacing: Self.gap) {
                    SwipeArchiveButton(dark: dark, iconName: archived ? "inbox" : "archive") {
                        onOpenChanged(false)
                        onArchive()
                    }
                    SwipeDeleteButton {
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
                .gesture(HorizontalPan(
                    onChanged: { dragChanged($0 * swipeSign) },
                    onEnded: { dragEnded($0 * swipeSign, $1 * swipeSign) }
                ))
                #else
                .simultaneousGesture(swipe)
                #endif
        }
        .opacity(appeared ? 1 : (entranceDelay == nil ? 0.92 : 0))
        .offset(y: appeared ? 0 : (entranceDelay == nil ? 3 : (reduceMotion ? 0 : 20)))
        .onAppear { animateIn() }
        .onChange(of: pageKey) { appeared = false; animateIn() }
        .onChange(of: isOpen) { _, open in
            withAnimation(Self.spring) { progress = open ? 1 : 0 }
        }
    }

    private func animateIn() {
        if let entranceDelay {
            // Ease-out quart: rises from below and settles without overshoot.
            withAnimation(.timingCurve(0.25, 1, 0.5, 1, duration: 0.5).delay(entranceDelay)) { appeared = true }
            return
        }
        withAnimation(.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.18)) { appeared = true }
    }

    private var card: some View {
        NoteCardFace(note: note, dark: dark, textSizeIndex: textSizeIndex, archived: archived, copied: copied)
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame = $0 }
        .onTapGesture(perform: onTap)
        #if os(macOS)
        // Right-click: the Mac's own menu.
        .contextMenu { NoteMenuItems(item: note) }
        #else
        .longPressLift { onLongPress(cardFrame) }
        #endif
        .overlay(alignment: .topTrailing) {
            if !archived { copyHitArea }
        }
    }

    private var copyHitArea: some View {
        Color.clear
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
            .onTapGesture {
                // While the check shows, taps are taken but do nothing.
                guard !copied else { return }
                onCopy()
                withAnimation(Self.iconSwap) { copied = true }
                Task {
                    try? await Task.sleep(for: .seconds(1.4))
                    withAnimation(Self.iconSwap) { copied = false }
                }
            }
    }

    private static let iconSwap = Animation.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.3)

    private func dragChanged(_ translation: CGFloat) {
        if dragStart == nil {
            dragStart = progress
            hapticFired = progress >= 0.92
            Haptics.prepareThreshold()
        }
        let next = min(max(dragStart! - translation / Self.extent, 0), 1.22)
        progress = next
        if !hapticFired, next >= 0.92 {
            hapticFired = true
            Haptics.threshold()
        }
    }

    private func dragEnded(_ translation: CGFloat, _ velocityX: CGFloat) {
        guard dragStart != nil else { return }
        dragStart = nil
        let velocity = -velocityX / Self.extent
        let open = progress > 0.38 || velocity > 1.6
        if open, !hapticFired { Haptics.threshold() }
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
}

/// A note card's look, without its gestures. The long press menu draws a
/// lifted copy of it over the frosted page.
struct NoteCardFace: View {
    var note: Item
    var dark: Bool
    var textSizeIndex: Int
    var archived = false
    var copied = false

    var body: some View {
        let hasTitle = !note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let text = (hasTitle ? note.title : note.content).trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(spacing: 12) {
            ClueIcon.item(note.icon).icon(20, Palette.iconColor(note.color, dark: dark))
            Text(text)
                .font(.nunito(NoteTextSizes.scaled(from: 16, textSizeIndex), hasTitle ? 700 : 400))
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textDirection(of: text)
            if !archived {
                // A quiet thumbtack before copy marks a pinned clue.
                if note.isPinned {
                    ClueIcon.line("thumbtack").icon(16, dark ? .white(0.3) : Palette.charcoal300)
                        .padding(2)
                        .accessibilityLabel("Pinned")
                }
                ZStack {
                    if copied {
                        ClueIcon.line("check").icon(20, dark ? .white(0.38) : Palette.charcoal500)
                            .transition(.blurScale)
                    } else {
                        ClueIcon.line("copy").icon(20, dark ? .white(0.38) : Palette.charcoal500)
                            .transition(.blurScale)
                    }
                }
                .frame(width: 20, height: 20)
                .padding(2)
            }
        }
        .padding(12)
        .glassRect(16)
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

#if os(macOS)
/// A clip that trims the left and right edges but lets content run past the
/// top and bottom, such as into the title bar.
private nonisolated struct SidesClip: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -10_000)) }
}
#endif

/// Swaps one icon for another: the leaving one shrinks and blurs away while
/// the arriving one grows in from a blur.
private struct BlurScale: ViewModifier {
    var active: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(active ? 0.4 : 1)
            .blur(radius: active ? 4 : 0)
            .opacity(active ? 0 : 1)
    }
}

extension AnyTransition {
    static var blurScale: AnyTransition {
        .modifier(active: BlurScale(active: true), identity: BlurScale(active: false))
    }
}

/// The view's bounds, left open below so a glow can run past its bottom edge.
nonisolated private struct OpenBottom: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + 2000))
    }
}
