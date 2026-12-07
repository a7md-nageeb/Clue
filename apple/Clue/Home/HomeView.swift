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
    @State private var pageKey = 0
    @FocusState private var searchFocused: Bool

    private var dark: Bool { scheme == .dark }
    private var totalCount: Int { counts.reduce(0) { $0 + $1.count } }
    private var hasTags: Bool { totalCount > 0 }
    private var searchTerm: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The chip filter. A search always looks through every note, so the
    /// chips show All while there is text in the search bar.
    /// The icon a new note from the + button starts with; nil for other ways in (widgets).
    @State private var createIcon: String?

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
                .onChange(of: model.path.isEmpty) { _, empty in if empty { createIcon = nil } }
                .hiddenNavigationBar()
                .navigationDestination(for: Route.self, destination: destination)
        }
        #else
        // The Mac's NavigationStack only crossfades, so pages get the same
        // move in and move out as iOS from a stack of our own.
        GeometryReader { geo in
            let depth = model.path.count
            ZStack {
                content
                    .offset(x: depth > 0 ? -geo.size.width * 0.3 : 0)
                ForEach(Array(model.path.enumerated()), id: \.offset) { index, route in
                    destination(route)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .shadow(color: .black.opacity(0.12), radius: 12)
                        .offset(x: index < depth - 1 ? -geo.size.width * 0.3 : 0)
                        .transition(.move(edge: .trailing))
                        .zIndex(Double(index + 1))
                        .environment(\.popPage) { if !model.path.isEmpty { model.path.removeLast() } }
                }
            }
            .animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.35), value: depth)
        }
        .clipped()
        .onChange(of: model.path.isEmpty) { _, empty in if empty { createIcon = nil } }
        #endif
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .create: NoteScreen(item: nil, initialIcon: createIcon, initialColor: createColor)
        case let .detail(note): NoteScreen(item: note)
        case .archive: ArchiveScreen()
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
                                        onLongPress: { frame in
                                            openSwipeId = nil
                                            Haptics.longPress()
                                            model.menuRequest = MoreMenuRequest(item: note, source: frame)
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
            TagChip(
                isActive: activeCategory == nil, dark: dark,
                colorFilter: colorFilter(on: nil),
                onPickColor: { pickColor($0, for: nil) },
                onOpenColorFilter: { openColorPopover(nil, $0) }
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
            .padding(.leading, 20)

            Rectangle()
                .fill(dark ? Color.white(0.12) : Color(argb: 0x1F1A1A1A))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 12)

            TagScroller(
                counts: counts, selected: activeCategory, color: activeColor, dark: dark,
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
            PrimaryButton(action: {
                // A filter chip picked at the top becomes the new note's icon.
                createIcon = activeCategory
                createColor = activeColor ?? counts.first { $0.category == activeCategory }?.color ?? .grey
                model.path.append(.create)
            }) {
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
        do {
            for try await page in model.store.observe({ db in
                // Searching reads every active note and ranks them with FuzzySearch.
                try Item.notePage(userId: userId, category: category, color: color, sort: sort, limit: term.isEmpty ? 500 : 100_000).fetchAll(db)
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
        Haptics.longPress()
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
            .offset(x: origin.x, y: origin.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.menuMotion(anchor: grow))
    }
}

// MARK: Filter & sort (the search bar's filter button)

extension HomeView {
    /// Just the icon when no filter is on; a tinted circle when a color filter is.
    fileprivate var filterButton: some View {
        let ink = dark ? Color.white(0.6) : Palette.charcoal500
        return Button(action: openFilterMenu) {
            ClueIcon.line("sliders")
                .icon(22, filtersOn ? Palette.primaryOcean : ink)
                .frame(width: 40, height: 40)
                .background {
                    if filtersOn { Circle().fill(Palette.primaryOcean.opacity(dark ? 0.24 : 0.14)) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filter and sort")
        .accessibilityValue([sort.title, activeColor?.name].compactMap { $0 }.joined(separator: ", "))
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
    /// exactly as wide as the bar: Sort by, Color, then Clear filter.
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
                MenuRow(icon: option == sort ? "check" : nil, label: option.title, iconColor: Palette.primaryOcean) {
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
        .glassRect(22)
        .padding(.leading, x)
        .padding(.bottom, max(0, size.height - bar.minY + 8))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .transition(.menuMotion(anchor: grow))
    }

    private func menuHeader(_ title: String) -> some View {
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
            .accessibilityLabel("\(color.name) only")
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
    var action: () -> Void
    @ViewBuilder var label: (Bool) -> Label

    var body: some View {
        label(isActive)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .glassCapsule(tint: isActive ? Palette.primaryOcean : nil)
            .contentShape(Capsule())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(HomeView.homeSpace)) } action: { frame = $0 }
            .onTapGesture {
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
                isEnabled: { onOpenColorFilter != nil && MenuMotion.shared.swipeForColorFilter },
                onSwipe: { onOpenColorFilter?(frame) }
            ))
            #endif
            #if os(macOS)
            // Right-click: the Mac's own menu with the color filter.
            .contextMenu { if let onPickColor { colorMenu(onPickColor) } }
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
                    SwiftUI.Label { Text(color.name) } icon: { Image(nsImage: Self.swatch(color, dark: dark)) }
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

/// The horizontally scrolling category chips, fading in at the left edge
/// once scrolled.
struct TagScroller: View {
    var counts: [CategoryCount]
    var selected: String?
    /// The color filter on the selected chip.
    var color: IconColor?
    var dark: Bool
    var onPickColor: (IconColor?, String) -> Void
    var onOpenColorFilter: (String, CGRect) -> Void
    var onSelect: (String) -> Void
    @State private var offset: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(counts, id: \.category) { entry in
                    TagChip(isActive: selected == entry.category, dark: dark,
                            colorFilter: selected == entry.category ? color : nil,
                            onPickColor: { onPickColor($0, entry.category) },
                            onOpenColorFilter: { onOpenColorFilter(entry.category, $0) }) {
                        onSelect(entry.category)
                    } label: { active in
                        let filter = active ? color : nil
                        HStack(spacing: 4) {
                            ClueIcon.item(entry.category)
                                .icon(20, active ? .white : (dark ? .white(0.7) : Palette.charcoal900))
                            Text("\(entry.count(in: filter))")
                                .font(.nunito(16))
                                .foregroundStyle(active ? Palette.ocean100 : (dark ? .white(0.38) : Palette.charcoal600))
                            if let filter { ColorFilterDot(color: filter, dark: dark, onActive: active) }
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
    /// iPhone: long press opens our more menu under the card, given its global frame.
    var onLongPress: (CGRect) -> Void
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
            ClueIcon.item(note.icon).icon(20, Palette.iconColor(note.color, dark: dark))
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
                .onTapGesture(perform: onCopy)
        }

    private func dragChanged(_ translation: CGFloat) {
        if dragStart == nil {
            dragStart = progress
            hapticFired = progress >= 0.92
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
