// New note (create_item_sheet.dart) and note detail (item_detail_sheet.dart).
// They share one layout: header, icon and title row, then the text area.
import ClueKit
import SwiftUI

struct NoteScreen: View {
    /// nil creates a new note.
    var item: Item?

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.popPage) private var popPage

    @State private var title: String
    @State private var content: String
    @State private var icon: String?
    @State private var color: IconColor
    /// The color already saved on the device. Colors save as soon as they're
    /// picked, so a color change alone never needs Save.
    @State private var savedColor: IconColor
    @State private var isPinned: Bool
    @State private var showTitle: Bool
    @State private var textSizeIndex: Int?
    @State private var showingIconPicker = false
    @State private var moreButtonFrame: CGRect = .zero
    @State private var showingTextSize = false
    @State private var saving = false
    @FocusState private var focus: Field?

    private enum Field { case title, content }

    /// The initial values pre-fill a new note, as for a shared link.
    init(
        item: Item?, initialContent: String? = nil, initialTitle: String? = nil,
        initialIcon: String? = nil, initialColor: IconColor = .grey
    ) {
        self.item = item
        let title = item?.title ?? initialTitle ?? ""
        _title = State(initialValue: title)
        _content = State(initialValue: item?.content ?? initialContent ?? "")
        _icon = State(initialValue: item?.icon ?? initialIcon)
        _color = State(initialValue: item?.color ?? initialColor)
        _savedColor = State(initialValue: item?.color ?? initialColor)
        _isPinned = State(initialValue: item?.isPinned ?? false)
        _showTitle = State(initialValue: item != nil || !title.isEmpty)
    }

    private var dark: Bool { scheme == .dark }
    private var isDetail: Bool { item != nil }
    private var sizeIndex: Int { textSizeIndex ?? model.noteTextSizeIndex }

    /// Detail only: Save appears once something is focused or changed.
    private var isEditing: Bool {
        guard let item else { return true }
        return focus != nil || title != item.title || content != item.content || icon != item.icon || color != savedColor
    }


    var body: some View {
        VStack(spacing: 0) {
            #if os(iOS)
            // 24 pt under the bar's buttons: the bar itself reaches 11 pt below
            // them, and the page's top padding gives the other 16 less 3.
            titleRow.padding(.top, -3)
            #else
            header
            titleRow.padding(.top, 24)
            #endif
            textArea.padding(.top, 12)
            // Below the card rather than inside it, so no rounded shape sits
            // in another, and as wide as the cards above it.
            if isDetail {
                copyButton
                    .padding(.top, 16)
            }
        }
        .padding([.horizontal, .top], 16)
        .padding(.bottom, HomeView.barInset)
        .ignoresSafeArea(.container, edges: .bottom)
        .background((dark ? Palette.darkSurface : Palette.lightBackground).ignoresSafeArea())
        #if os(iOS)
        .toolbar { toolbarItems }
        #else
        .hiddenNavigationBar()
        #endif
        .sheet(isPresented: $showingIconPicker) {
            IconPickerSheet(noteTitle: title, noteContent: content, color: color, onColor: applyColor) {
                icon = $0
                applyColor($1)
            }
        }
        .sheet(isPresented: $showingTextSize) {
            TextSizeSheet(index: Binding(get: { sizeIndex }, set: { textSizeIndex = $0 }))
        }
        .onAppear {
            if !isDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focus = .content }
            }
        }
    }

    // MARK: Header

    #if os(iOS)
    /// Save, text size and more, as system bar buttons beside the back button.
    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        let ink = dark ? Color.white : Palette.charcoal900
        if isDetail {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    focus = nil
                    showingTextSize = true
                } label: {
                    HStack(spacing: 2) {
                        ClueIcon.line("text-t").icon(22, ink)
                        ClueIcon.line("chevrons-up-down").icon(18, ink)
                    }
                }
                .accessibilityLabel("Text size")
            }
            // Its own glass button, not grouped with the text size one.
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: openMenu) {
                    ClueIcon.line("dots-three-horizontal").icon(22, ink)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { moreButtonFrame = $0 }
                .accessibilityLabel("More")
            }
        }
        if isEditing {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await save() } } label: {
                    Text("Save").font(.nunito(16, 700))
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.primaryOcean)
            }
        }
    }
    #endif

    private var header: some View {
        HStack(spacing: 0) {
            SecondaryButton(action: { dismiss.page(popPage) }) {
                ClueIcon.line("arrow-left").icon(24, dark ? .white : Palette.charcoal900)
            }
            .frame(width: 48, height: 48)
            Spacer()
            HStack(spacing: 12) {
                if isEditing { saveButton }
                if isDetail {
                    textSizeButton
                    moreButton
                }
            }
        }
        .frame(height: 48)
        .animation(.easeOut(duration: 0.18), value: isEditing)
    }

    private var saveButton: some View {
        PrimaryButton(action: { Task { await save() } }) {
            HStack(spacing: 6) {
                ClueIcon.line("check").icon(24, Palette.ocean50)
                Text("Save").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
            }
        }
        .frame(width: 96, height: 48)
    }

    private var textSizeButton: some View {
        SecondaryButton(action: {
            focus = nil
            showingTextSize = true
        }) {
            HStack(spacing: 4) {
                ClueIcon.line("text-t").icon(24, dark ? .white : Palette.charcoal900)
                ClueIcon.line("chevrons-up-down").icon(24, dark ? .white : Palette.charcoal900)
            }
        }
        .frame(width: 80, height: 48)
        .accessibilityLabel("Text size")
    }

    /// Opens our more menu under the button.
    private var moreButton: some View {
        SecondaryButton(action: openMenu) {
            ClueIcon.line("dots-three-horizontal").icon(24, dark ? .white : Palette.charcoal900)
        }
        .frame(width: 48, height: 48)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { moreButtonFrame = $0 }
        .accessibilityLabel("More")
    }

    private func openMenu() {
        guard let current = menuItem else { return }
        focus = nil
        model.menuRequest = MoreMenuRequest(
            item: current,
            source: moreButtonFrame,
            sourceRadius: 24,
            alignTrailing: true,
            titleOverride: title,
            contentOverride: content,
            onPinnedChanged: { isPinned = $0 },
            onColorChanged: { color = $0; savedColor = $0 }
        )
    }

    /// The note as shown, with its unsaved pin and color.
    private var menuItem: Item? {
        guard var current = item else { return nil }
        current.isPinned = isPinned
        current.color = color
        return current
    }

    /// Shows `new` at once and, for a saved clue, saves it straight away like
    /// the long-press menu does. A new clue keeps it until it's saved.
    private func applyColor(_ new: IconColor) {
        color = new
        guard var current = item, new != savedColor else { return }
        let previous = savedColor
        current.color = previous
        savedColor = new
        Task {
            if !(await model.setIconColor(current, new)) {
                savedColor = previous
                color = previous
            }
        }
    }

    // MARK: Icon and title

    @ViewBuilder
    private var titleRow: some View {
        ZStack {
            if showTitle {
                HStack(spacing: 12) {
                    iconButton
                    titleField
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 16) {
                    chip(
                        icon: icon.map { ClueIcon.item($0) } ?? ClueIcon.line("star"),
                        label: icon.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Add Icon",
                        filled: icon != nil,
                        action: openIconPicker
                    )
                    chip(
                        icon: nil,
                        label: title.isEmpty ? "Add Title" : title,
                        filled: !title.isEmpty,
                        action: {
                            showTitle = true
                            DispatchQueue.main.async { focus = .title }
                        }
                    )
                }
                .transition(.opacity)
            }
        }
        .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.24), value: showTitle)
    }

    private func chip(icon: Image?, label: String, filled: Bool, action: @escaping () -> Void) -> some View {
        // A picked icon shows in the text color, so it stays visible in dark mode.
        // The icon itself takes the note's color.
        let textColor = filled ? (scheme == .dark ? Color.white : Palette.ocean900) : Palette.primaryOcean
        let shape = RoundedRectangle(cornerRadius: 12)
        return HStack(spacing: 8) {
            // The placeholder star is part of the button, so it's blue like its label.
            if let icon { icon.icon(24, filled ? Palette.iconColor(color, dark: dark) : Palette.primaryOcean) }
            Text(label).font(.nunito(16, 700)).foregroundStyle(textColor).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .glassRect(12, interactive: true)
        .contentShape(shape)
        .onTapGesture(perform: action)
    }


    private var iconButton: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return (icon.map { ClueIcon.item($0) } ?? ClueIcon.line("star"))
            // No icon yet: the blue placeholder star; the note's color only once one is picked.
            .icon(24, icon == nil ? Palette.primaryOcean : Palette.iconColor(color, dark: dark))
            .frame(width: 48, height: 48)
            .glassRect(12, interactive: true)
            .contentShape(shape)
            .onTapGesture(perform: openIconPicker)
    }

    private var titleField: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return TextField("", text: $title, prompt: Text("Enter Title")
            .font(.nunito(16))
            .foregroundStyle(dark ? Color.white(0.38) : Color(argb: 0x590F2343)))
            .font(.nunito(16, 700))
            .foregroundStyle(dark ? .white : Palette.ocean900)
            .capitalization(.sentences)
            .focused($focus, equals: .title)
            .padding(.horizontal, 12)
            .frame(height: 48)
            .glassRect(12)
    }

    private func openIconPicker() {
        focus = nil
        showingIconPicker = true
    }

    // MARK: Text

    private var textArea: some View {
        let size = NoteTextSizes.scaled(from: 18, sizeIndex)
        let lineGap = max(0, size * 26 / 18 - Nunito.lineHeight("Nunito-Medium", size: size))
        let shape = RoundedRectangle(cornerRadius: 16)
        let active = focus == .content
        return VStack(alignment: .leading, spacing: 12) {
            TextEditor(text: $content)
                .font(.nunito(size, 500))
                .tracking(-0.25)
                .lineSpacing(lineGap)
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .scrollContentBackground(.hidden)
                .focused($focus, equals: .content)
                // UITextView's own insets: 5 pt sides, 8 pt top.
                .padding(.horizontal, -5)
                .padding(.top, -8)
                .overlay(alignment: .topLeading) {
                    if content.isEmpty {
                        Text("Enter Text")
                            .font(.nunito(size, 500))
                            .tracking(-0.25)
                            .foregroundStyle(dark ? Color.white(0.38) : Color(argb: 0x590F2343))
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassRect(16)
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.primaryOcean.opacity(active ? 0.35 : 0), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.18), value: active)
    }

    @ViewBuilder
    private var copyButton: some View {
        if !isEditing {
            PrimaryButton(action: copyText) {
                HStack(spacing: 8) {
                    ClueIcon.line("copy").icon(20, Palette.ocean50)
                    Text("Copy Text").font(.nunito(16, 700)).foregroundStyle(Palette.ocean50)
                }
                .padding(.vertical, 16)
            }
            .frame(height: 56)
        } else {
            SecondaryButton(action: copyText) {
                HStack(spacing: 8) {
                    ClueIcon.line("copy").icon(20, dark ? .white : Palette.ocean900)
                    Text("Copy Text").font(.nunito(14, 700)).foregroundStyle(dark ? .white : Palette.ocean900)
                }
                .padding(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 16))
            }
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func copyText() {
        guard !content.isEmpty else { return }
        Clipboard.copy(content)
        Haptics.copySuccess()
        model.toasts.show("Copied to clipboard!")
    }

    // MARK: Save

    private func save() async {
        guard !saving else { return }
        let body = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        saving = true
        defer { saving = false }
        let heading = showTitle ? title.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let saved = if let item {
            await model.updateNote(item, title: heading, content: body, icon: icon, color: color)
        } else {
            await model.createNote(title: heading, content: body, icon: icon, color: color)
        }
        if saved {
            dismiss.page(popPage)
            model.toasts.show("Saved!")
        } else {
            model.toasts.show(
                "Couldn’t save on this device. Your draft is still here. Check available storage and try again.",
                isSuccess: false)
        }
    }
}

// MARK: Icon picker (IconPickerSheet in edit_item_screen.dart)

/// A labelled run of icons in the picker's grid.
struct IconSection: Identifiable {
    var title: String?
    var icons: [String]
    var id: String { title ?? "" }
}

struct IconPickerSheet: View {
    /// The note being edited, for the Suggested tab.
    var noteTitle = ""
    var noteContent = ""
    /// The note's color; picking a dot recolors the grid, picking an icon saves both.
    var color: IconColor = .grey
    /// Called as soon as a dot is picked, so the note takes the color without an icon.
    var onColor: ((IconColor) -> Void)? = nil
    var onSelect: (String, IconColor) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var selectedTab: String?
    @State private var recent: [String] = []
    @State private var suggested: [String] = []
    @State private var picked: IconColor?
    private var pickedColor: IconColor { picked ?? color }

    /// Suggestions and recently used icons together.
    private static let suggestedTab = "Suggested"
    /// The note-friendly groups from icon-tags.json, limited to icons this build ships.
    private static let groups = IconTags.groups
        .map { (name: $0.name, icons: $0.icons.filter(IconCatalog.allSet.contains)) }
        .filter { !$0.icons.isEmpty }
    private var dark: Bool { scheme == .dark }

    /// Suggested (six icons matching the note's words, then recently used) opens first when it has any.
    private var tabs: [String] {
        (suggested.isEmpty && recent.isEmpty ? [] : [Self.suggestedTab])
            + Self.groups.map(\.name)
    }

    private var activeTab: String {
        if let selectedTab, tabs.contains(selectedTab) { return selectedTab }
        return tabs[0]
    }

    private func icons(for tab: String) -> [String] {
        switch tab {
        case Self.suggestedTab: suggestedSections.flatMap(\.icons)
        default: Self.groups.first { $0.name == tab }?.icons ?? []
        }
    }

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        VStack(spacing: 0) {
            HStack {
                Text("Select icon")
                    .font(.nunito(24, 700))
                    .foregroundStyle(dark ? .white : Palette.charcoal900)
                Spacer()
                SecondaryButton(action: { dismiss() }) {
                    ClueIcon.line("x").icon(24, dark ? .white : Palette.ocean900)
                }
                .frame(width: 48, height: 48)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16 + 5 + 16)

            // Color first, then the icon search.
            GlassEffectContainer(spacing: 8) {
                IconColorDots(selected: pickedColor, dark: dark, dotSize: 20, tiles: true) {
                    picked = $0
                    onColor?($0)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            searchField.padding(.horizontal, 20).padding(.top, 24)

            if query.isEmpty {
                tabBar.padding(.top, 16)
                #if os(iOS)
                TabView(selection: Binding(get: { activeTab }, set: { selectedTab = $0 })) {
                    ForEach(tabs, id: \.self) { tab in
                        page(tab).tag(tab)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .padding(.top, 12)
                #else
                // No paged TabView on macOS: the tab bar switches pages.
                page(activeTab).padding(.top, 12)
                #endif
            } else {
                // Names, tags and typos, best match first (IconSearch).
                let results = IconSearch.search(query).filter(IconCatalog.allSet.contains)
                Group {
                    if results.isEmpty {
                        Text("No icons match your search")
                            .font(.nunito(16, 500))
                            .foregroundStyle(dark ? Color.white(0.6) : Palette.charcoal500)
                            .frame(maxHeight: .infinity)
                    } else {
                        grid(results)
                    }
                }
                .padding(.top, 12)
            }
        }
        // The grid runs to the sheet's bottom edge and fades out there.
        .ignoresSafeArea(.container, edges: .bottom)
        .overlay(alignment: .top) {
            Capsule()
                .fill(dark ? Color.white(0.18) : Palette.ocean900.opacity(0.12))
                .frame(width: 48, height: 5)
                .padding(.top, 16)
        }
        .presentationDetents([.fraction(0.8)])
        .presentationCornerRadius(28)
        .presentationDragIndicator(.hidden)
        .task {
            suggested = IconSearch.suggestions(title: noteTitle, content: noteContent)
                .filter(IconCatalog.allSet.contains)
            await loadRecent()
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            ClueIcon.line("magnifying-glass").icon(24, dark ? .white(0.38) : Palette.charcoal500)
            TextField("", text: $search, prompt: Text("Search 700+ icons...")
                .font(.nunito(16, 500))
                .foregroundStyle(dark ? Color.white(0.38) : Palette.charcoal500))
                .font(.nunito(16, 500))
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .autocorrectionDisabled()
                .capitalization(.never)
            if !search.isEmpty {
                ClueIcon.solid("x-circle").icon(20, dark ? .white(0.38) : Palette.charcoal400)
                    .padding(.leading, 12).padding(.trailing, 2)
                    .contentShape(Rectangle())
                    .onTapGesture { search = "" }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .glassCapsule(interactive: false)
    }

    private var tabBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(tabs, id: \.self) { tab in
                        let active = tab == activeTab
                        Text(tab)
                            .font(.nunito(16, 700))
                            .foregroundStyle(active ? .white : (dark ? .white(0.7) : Palette.charcoal900))
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .glassCapsule(tint: active ? Palette.primaryOcean : nil)
                            .id(tab)
                            .onTapGesture { selectedTab = tab }
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            // The chips' glass (and its press stretch) draws past the 32 pt row.
            .scrollClipDisabled()
            .frame(height: 32)
            .onChange(of: activeTab) { _, tab in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(tab, anchor: .center) }
            }
        }
    }

    @ViewBuilder private func page(_ tab: String) -> some View {
        if tab == Self.suggestedTab { grid(sections: suggestedSections) } else { grid(icons(for: tab)) }
    }

    private func grid(_ icons: [String]) -> some View {
        grid(sections: [IconSection(title: nil, icons: icons)])
    }

    /// The Suggested tab: up to six suggestions on top, then recently used.
    private var suggestedSections: [IconSection] {
        let top = Array(suggested.prefix(6))
        let shown = Set(top)
        let rest = recent.filter { !shown.contains($0) }
        return (top.isEmpty ? [] : [IconSection(title: "Suggestions", icons: top)])
            + (rest.isEmpty ? [] : [IconSection(title: "Recently used", icons: rest)])
    }

    /// Icons in sections, each with an optional label across the grid.
    private func grid(sections: [IconSection]) -> some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 12) {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.icons, id: \.self) { name in tile(name) }
                    } header: {
                        if let title = section.title {
                            Text(title)
                                .font(.nunito(14, 700))
                                .foregroundStyle(dark ? Color.white(0.6) : Palette.charcoal500)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, section.id == sections.first?.id ? 0 : 12)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            // Room for the tiles' glass to stretch when pressed, and for the
            // last row to scroll clear of the fade and the home indicator.
            .padding(.top, 8)
            .padding(.bottom, 56)
        }
        .scrollDismissesKeyboard(.immediately)
        // Soft edges instead of a hard cut: the grid fades out under the tabs
        // and toward the bottom of the sheet.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 40)
            }
        }
    }

    private func tile(_ name: String) -> some View {
        ClueIcon.item(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(Palette.iconColor(pickedColor, dark: dark))
            .padding(10)
            .aspectRatio(1, contentMode: .fit)
            .glassRect(16, interactive: true)
            // Tiles settle in as they scroll on and shrink away as they leave.
            .scrollTransition(.animated(.easeOut(duration: 0.2))) { tile, phase in
                tile.opacity(phase.isIdentity ? 1 : 0.4)
                    .scaleEffect(phase.isIdentity ? 1 : 0.9)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect(name, pickedColor)
                dismiss()
            }
            // The icon's name: VoiceOver, hover on the Mac and a long press on iOS.
            .accessibilityElement()
            .accessibilityLabel(IconSearch.name(ofId: name))
            .accessibilityAddTraits(.isButton)
            .help(IconSearch.name(ofId: name))
            #if os(iOS)
            .contextMenu {
                Button {
                    onSelect(name, pickedColor)
                    dismiss()
                } label: {
                    Label { Text(IconSearch.name(ofId: name)) } icon: { ClueIcon.item(name).renderingMode(.template) }
                }
            }
            #endif
    }

    private func loadRecent() async {
        let userId = model.userId
        let notes = (try? await model.store.writer.read { db in
            try Item.notePage(userId: userId, limit: 10_000).fetchAll(db)
        }) ?? []
        var seen = Set<String>()
        recent = notes.compactMap(\.icon).map(IconRenames.current)
            .filter { IconCatalog.allSet.contains($0) && seen.insert($0).inserted }
    }
}

// MARK: Text size (note_text_size_sheet.dart)

struct TextSizeSheet: View {
    @Binding var index: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(dark ? Color.white(0.18) : Palette.charcoal200)
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
            Text("Text Size")
                .font(.nunito(16, 700))
                .foregroundStyle(dark ? .white(0.5) : Palette.charcoal400)
                .padding(.top, 20)
            NoteTextSizeControl(index: $index, dark: dark)
                .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 28, trailing: 16))
        .presentationDetents([.height(12 + 4 + 20 + 22 + 12 + 72 + 28 + 34)])
        .presentationCornerRadius(28)
        .presentationDragIndicator(.hidden)
        .presentationBackgroundInteraction(.disabled)
    }
}

struct NoteTextSizeControl: View {
    @Binding var index: Int
    var dark: Bool
    var showBackground = true

    var body: some View {
        let row = HStack(spacing: 12) {
            letter(14)
            DiscreteSizeSlider(index: $index, dark: dark)
            letter(22)
        }
        if showBackground {
            row.padding(.horizontal, 16)
                .frame(height: 72)
                .background(GlassCard(radius: 16))
        } else {
            row
        }
    }

    private func letter(_ size: CGFloat) -> some View {
        Text("A")
            .font(.nunito(size, 700))
            .foregroundStyle(dark ? .white(0.45) : Palette.charcoal400)
            .accessibilityHidden(true)
    }
}

private struct DiscreteSizeSlider: View {
    @Binding var index: Int
    var dark: Bool

    private let thumbWidth: CGFloat = 32
    private let thumbHeight: CGFloat = 20
    private let trackHeight: CGFloat = 4
    private let height: CGFloat = 52
    private let tickGap: CGFloat = 6
    private let steps = 5
    private static let labels = ["Smallest", "Smaller", "Default", "Larger", "Largest"]

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let usable = width - thumbWidth
            let thumbTop = (height - thumbHeight - tickGap) / 2
            let fraction = CGFloat(index) / CGFloat(steps - 1)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(dark ? Color.white(0.16) : Palette.charcoal200)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(dark ? .white : Palette.ocean900).frame(width: width * fraction)
                    }
                    .clipShape(Capsule())
                    .frame(height: trackHeight)
                    .offset(y: thumbTop + (thumbHeight - trackHeight) / 2)
                ForEach(0..<steps, id: \.self) { i in
                    let dot: CGFloat = i == 2 ? 6 : 4
                    Circle()
                        .fill(i == 2 ? Palette.ocean300 : (dark ? Color.white(0.28) : Palette.charcoal300))
                        .frame(width: dot, height: dot)
                        .offset(x: thumbWidth / 2 + CGFloat(i) / CGFloat(steps - 1) * usable - 2,
                                y: height - 2 - dot)
                }
                Capsule()
                    .fill(dark ? Palette.charcoal50 : .white)
                    .frame(width: thumbWidth, height: thumbHeight)
                    .shadow(color: Color(argb: 0x1A141414), radius: 2, y: 1)
                    .hairlineShadow()
                    .offset(x: fraction * usable, y: thumbTop)
                    .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.18), value: index)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { update($0.location.x, width: width) })
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Self.labels[index])
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if index < steps - 1 { index += 1 }
            case .decrement: if index > 0 { index -= 1 }
            @unknown default: break
            }
        }
    }

    private func update(_ x: CGFloat, width: CGFloat) {
        let usable = max(1, width - thumbWidth)
        let t = min(max((x - thumbWidth / 2) / usable, 0), 1)
        let next = Int((t * CGFloat(steps - 1)).rounded())
        if next != index {
            Haptics.selection()
            index = next
        }
    }
}
