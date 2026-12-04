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

    @State private var title: String
    @State private var content: String
    @State private var icon: String?
    @State private var isPinned: Bool
    @State private var showTitle: Bool
    @State private var textSizeIndex: Int?
    @State private var showingIconPicker = false
    @State private var showingTextSize = false
    @State private var saving = false
    @State private var moreButtonFrame: CGRect = .zero
    @FocusState private var focus: Field?

    private enum Field { case title, content }

    /// The initial values pre-fill a new note, as for a shared link.
    init(item: Item?, initialContent: String? = nil, initialTitle: String? = nil, initialIcon: String? = nil) {
        self.item = item
        let title = item?.title ?? initialTitle ?? ""
        _title = State(initialValue: title)
        _content = State(initialValue: item?.content ?? initialContent ?? "")
        _icon = State(initialValue: item?.icon ?? initialIcon)
        _isPinned = State(initialValue: item?.isPinned ?? false)
        _showTitle = State(initialValue: item != nil || !title.isEmpty)
    }

    private var dark: Bool { scheme == .dark }
    private var isDetail: Bool { item != nil }
    private var sizeIndex: Int { textSizeIndex ?? model.noteTextSizeIndex }

    /// Detail only: Save appears once something is focused or changed.
    private var isEditing: Bool {
        guard let item else { return true }
        return focus != nil || title != item.title || content != item.content || icon != item.icon
    }

    private var menuOpen: Bool { isDetail && model.menuRequest != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            titleRow.padding(.top, 24)
            textArea.padding(.top, 16)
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
        .hiddenNavigationBar()
        .sheet(isPresented: $showingIconPicker) {
            IconPickerSheet(noteTitle: title, noteContent: content) { icon = $0 }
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

    private var header: some View {
        HStack(spacing: 0) {
            SecondaryButton(action: { dismiss() }) {
                ClueIcon.line("arrow-left-alt2").icon(24, dark ? .white : Palette.charcoal900)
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
                ClueIcon.line("checkmark").icon(24, Palette.ocean50)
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
                ClueIcon.line("text").icon(24, dark ? .white : Palette.charcoal900)
                ClueIcon.line("arrows-upDown-alt2").icon(24, dark ? .white : Palette.charcoal900)
            }
        }
        .frame(width: 80, height: 48)
        .accessibilityLabel("Text size")
    }

    private var moreButton: some View {
        Group {
            if menuOpen {
                ClueIcon.line("more-horizontal").icon(24, dark ? .white : Palette.ocean900)
                    .frame(width: 48, height: 48)
                    .clueGlass(Circle(), tint: Palette.primaryOcean.opacity(0.25))
            } else {
                SecondaryButton(action: openMenu) {
                    ClueIcon.line("more-horizontal").icon(24, dark ? .white : Palette.charcoal900)
                }
                .frame(width: 48, height: 48)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { moreButtonFrame = $0 }
    }

    private func openMenu() {
        guard var current = item else { return }
        focus = nil
        current.isPinned = isPinned
        model.menuRequest = MoreMenuRequest(
            item: current,
            anchor: moreButtonFrame.origin,
            placement: .belowTopRight,
            titleOverride: title,
            contentOverride: content,
            onPinnedChanged: { isPinned = $0 }
        )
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
        // A picked icon shows in the text colour, so it stays visible in dark mode.
        let color = filled ? (scheme == .dark ? Color.white : Palette.ocean900) : Palette.primaryOcean
        let shape = RoundedRectangle(cornerRadius: 12)
        return HStack(spacing: 8) {
            if let icon { icon.icon(24, color) }
            Text(label).font(.nunito(16, 700)).foregroundStyle(color).lineLimit(1)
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
            .icon(24, Palette.primaryOcean)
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
            await model.updateNote(item, title: heading, content: body, icon: icon)
        } else {
            await model.createNote(title: heading, content: body, icon: icon)
        }
        if saved {
            dismiss()
            model.toasts.show("Saved!")
        } else {
            model.toasts.show(
                "Couldn’t save on this device. Your draft is still here. Check available storage and try again.",
                isSuccess: false)
        }
    }
}

// MARK: Icon picker (IconPickerSheet in edit_item_screen.dart)

struct IconPickerSheet: View {
    /// The note being edited, for the Suggested tab.
    var noteTitle = ""
    var noteContent = ""
    var onSelect: (String) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var selectedTab: String?
    @State private var recent: [String] = []
    @State private var suggested: [String] = []

    private static let suggestedTab = "Suggested"
    private static let recentTab = "Recently Used"
    private var dark: Bool { scheme == .dark }

    /// Suggested (icons matching the note's words) opens first when there are any.
    private var tabs: [String] {
        (suggested.isEmpty ? [] : [Self.suggestedTab])
            + (recent.isEmpty ? [] : [Self.recentTab])
            + IconCatalog.categories.map(\.name)
    }

    private var activeTab: String {
        if let selectedTab, tabs.contains(selectedTab) { return selectedTab }
        return tabs[0]
    }

    private func icons(for tab: String) -> [String] {
        switch tab {
        case Self.suggestedTab: suggested
        case Self.recentTab: recent
        default: IconCatalog.categories.first { $0.name == tab }?.icons ?? []
        }
    }

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        VStack(spacing: 0) {
            HStack {
                Text("Choose Icon")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(dark ? .white : Palette.charcoal900)
                Spacer()
                SecondaryButton(action: { dismiss() }) {
                    ClueIcon.line("x").icon(24, dark ? .white : Palette.ocean900)
                }
                .frame(width: 48, height: 48)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16 + 5 + 16)

            searchField.padding(.horizontal, 20).padding(.top, 12)

            if query.isEmpty {
                tabBar.padding(.top, 16)
                #if os(iOS)
                TabView(selection: Binding(get: { activeTab }, set: { selectedTab = $0 })) {
                    ForEach(tabs, id: \.self) { tab in
                        grid(icons(for: tab)).tag(tab)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .padding(.top, 16)
                #else
                // No paged TabView on macOS: the tab bar switches pages.
                grid(icons(for: activeTab)).padding(.top, 16)
                #endif
            } else {
                // Names, tags and typos, best match first (IconSearch).
                let results = IconSearch.search(query).filter(IconCatalog.allSet.contains)
                Group {
                    if results.isEmpty {
                        Text("No icons match your search").frame(maxHeight: .infinity)
                    } else {
                        grid(results)
                    }
                }
                .padding(.top, 16)
            }
        }
        .padding(.bottom, 16)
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
            ClueIcon.line("search").icon(24, dark ? .white(0.38) : Palette.charcoal500)
            TextField("", text: $search, prompt: Text("Search 700+ icons...")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(dark ? Color.white(0.38) : Palette.charcoal500))
                .font(.system(size: 16, weight: .medium))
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
            .frame(height: 32)
            .onChange(of: activeTab) { _, tab in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(tab, anchor: .center) }
            }
        }
    }

    private func grid(_ icons: [String]) -> some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 12) {
                ForEach(icons, id: \.self) { name in
                    ClueIcon.item(name)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(dark ? .white(0.7) : Palette.primaryOcean)
                        .padding(10)
                        .aspectRatio(1, contentMode: .fit)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(dark ? Color.white(0.06) : .white)
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                                    dark ? Color.white(0.08) : Color(argb: 0x14141414), lineWidth: 1))
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onSelect(name)
                            dismiss()
                        }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func loadRecent() async {
        let userId = model.userId
        let notes = (try? await model.store.writer.read { db in
            try Item.notePage(userId: userId, limit: 10_000).fetchAll(db)
        }) ?? []
        var seen = Set<String>()
        recent = notes.compactMap(\.icon).filter { IconCatalog.allSet.contains($0) && seen.insert($0).inserted }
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
