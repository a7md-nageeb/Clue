import ClueKit
import SwiftUI
import UIKit

/// The list of clues shown in the AutoFill sheet.
struct AutoFillPicker: View {
    @Bindable var model: AutoFillModel
    var onPick: (String) -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Clue")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: onCancel)
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .signedOut:
            message("person.crop.circle", "Open Clue to sign in",
                    "Your clues show up here once you sign in or use guest mode.")
        case .locked:
            VStack(spacing: 16) {
                message("lock", "Clue is locked", "Unlock to see your clues.")
                Button("Unlock", action: model.retryUnlock)
                    .buttonStyle(.borderedProminent)
            }
        case .failed:
            message("exclamationmark.triangle", "Couldn't load your clues",
                    "Open Clue once, then try again.")
        case .ready(let items) where items.isEmpty:
            message("note.text", "No clues yet", "Clues you save in Clue show up here.")
        case .ready:
            list
        }
    }

    private var list: some View {
        List(model.results) { item in
            Button { onPick(AutoFillModel.text(for: item)) } label: {
                AutoFillRow(item: item)
            }
            .buttonStyle(.plain)
        }
        .listStyle(.plain)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search clues")
        .overlay {
            if model.results.isEmpty {
                ContentUnavailableView.search(text: model.query)
            }
        }
    }

    private func message(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(detail))
    }
}

private struct AutoFillRow: View {
    let item: Item
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            Image(Self.assetName(item.category))
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .foregroundStyle(AutoFillPalette.icon(item.color, dark: scheme == .dark))
                .frame(width: 36, height: 36)
                .background(AutoFillPalette.tile(item.color, dark: scheme == .dark),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            // Titles only; a clue without one shows its content instead.
            Text(trimmedTitle.isEmpty ? contentLine : trimmedTitle)
                .font(trimmedTitle.isEmpty ? .body : .body.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 0)
            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private var trimmedTitle: String { item.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var contentLine: String {
        item.content.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
    }

    /// `item/<icon>` from the shared Icons catalog, or the note icon.
    private static func assetName(_ icon: String) -> String {
        let name = "item/\(icon)"
        return UIImage(named: name) != nil ? name : "item/note"
    }
}

/// The app's icon colors (Clue/Design/IconColors.swift), copied so the
/// extension doesn't pull in the app's design code.
private enum AutoFillPalette {
    static func icon(_ color: IconColor, dark: Bool) -> Color {
        switch color {
        case .grey: dark ? hex(0xE5E5E8) : hex(0x5C5C5E)
        case .blue: hex(0x669DF2)
        case .red: hex(0xFF6464)
        case .yellow: dark ? hex(0xFFDC49) : hex(0xFFE472)
        case .green: dark ? hex(0x2CC75C) : hex(0x1BA546)
        case .purple: hex(0x796AD1)
        }
    }

    static func tile(_ color: IconColor, dark: Bool) -> Color {
        switch color {
        case .grey: dark ? hex(0x292929) : hex(0xE5E5E8)
        case .blue: dark ? hex(0x0F2343) : hex(0xF0F6FF)
        case .red: dark ? hex(0x551010) : hex(0xFFEFEF)
        case .yellow: dark ? hex(0x554504) : hex(0xFFFBED)
        case .green: dark ? hex(0x046121) : hex(0xEEFFF3)
        case .purple: dark ? hex(0x1D173F) : hex(0xF5F3FF)
        }
    }

    private static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }
}
