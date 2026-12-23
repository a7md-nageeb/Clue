// The quick paste picker: a search field and the matching clues. Arrow keys
// move, Return pastes, Escape closes.
import ClueKit
import SwiftUI

struct QuickPasteView: View {
    @Bindable var model: QuickPasteModel
    var onPick: (Item) -> Void
    var onCancel: () -> Void
    var onUnlock: () -> Void

    @FocusState private var searchFocused: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(String(localized: "Search clues", table: "ClueMac"), text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($searchFocused)
                    .onSubmit(pickSelected)
                    .onKeyPress(.downArrow) { model.moveSelection(1); return .handled }
                    .onKeyPress(.upArrow) { model.moveSelection(-1); return .handled }
                    .onKeyPress(.escape) { onCancel(); return .handled }
                Text(GlobalHotKey.quickPasteLabel)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 440, height: 380)
        .background(.regularMaterial)
        .onAppear { searchFocused = true }
        .onChange(of: model.query) { model.selection = 0 }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .signedOut:
            ContentUnavailableView(String(localized: "Open Clue to sign in", table: "ClueMac"), systemImage: "person.crop.circle",
                                   description: Text("Your clues show up here once you sign in or use guest mode.", tableName: "ClueMac"))
        case .locked:
            VStack(spacing: 12) {
                ContentUnavailableView(String(localized: "Clue is locked", table: "ClueMac"), systemImage: "lock",
                                       description: Text("Unlock to see your clues.", tableName: "ClueMac"))
                Button(String(localized: "Unlock", table: "ClueMac"), action: onUnlock).buttonStyle(.borderedProminent)
            }
        case .ready(let items) where items.isEmpty:
            ContentUnavailableView(String(localized: "No clues yet", table: "ClueMac"), systemImage: "note.text",
                                   description: Text("Clues you save in Clue show up here.", tableName: "ClueMac"))
        case .ready:
            list
        }
    }

    private var list: some View {
        let results = model.results
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                        QuickPasteRow(item: item, selected: index == model.selection, dark: scheme == .dark)
                            .id(item.id)
                            .onTapGesture { onPick(item) }
                            .onHover { if $0 { model.selection = index } }
                    }
                }
                .padding(6)
            }
            .overlay {
                if results.isEmpty { ContentUnavailableView.search(text: model.query) }
            }
            .onChange(of: model.selection) {
                guard results.indices.contains(model.selection) else { return }
                proxy.scrollTo(results[model.selection].id)
            }
        }
    }

    private func pickSelected() {
        let results = model.results
        guard results.indices.contains(model.selection) else { return }
        onPick(results[model.selection])
    }
}

private struct QuickPasteRow: View {
    let item: Item
    let selected: Bool
    let dark: Bool

    var body: some View {
        HStack(spacing: 10) {
            ClueIcon.item(item.icon)
                .icon(16, Palette.iconColor(item.color, dark: dark))
                .frame(width: 30, height: 30)
                .background(Palette.iconTile(item.color, dark: dark),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            // Titles only; a clue without one shows its content instead.
            Text(trimmedTitle.isEmpty ? contentLine : trimmedTitle)
                .font(trimmedTitle.isEmpty ? .body : .body.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 0)
            if item.isPinned {
                Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(selected ? Color.accentColor.opacity(0.18) : .clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }

    private var trimmedTitle: String { item.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var contentLine: String {
        item.content.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
    }
}
