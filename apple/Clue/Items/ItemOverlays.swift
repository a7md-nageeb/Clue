// The note more menu (item_more_menu.dart) and the delete confirmation
// sheet (delete_item_sheet.dart). Both sit above the navigation stack.
import ClueKit
import SwiftUI
import UIKit

struct MoreMenuRequest: Identifiable {
    enum Placement { case belowTopRight, atPointer }

    let id = UUID()
    var item: Item
    /// Global point: the top of the ⋯ button, or the pressed card's centre.
    var anchor: CGPoint
    var placement: Placement
    /// The detail screen passes its unsaved text so Share uses it.
    var titleOverride: String?
    var contentOverride: String?
    var onPinnedChanged: ((Bool) -> Void)?
}

struct MoreMenuOverlay: View {
    @Environment(AppModel.self) private var model
    static let width: CGFloat = 224

    var body: some View {
        GeometryReader { geo in
            if let request = model.menuRequest {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.menuRequest = nil }
                    menu(request)
                        .frame(width: Self.width)
                        .offset(position(request, in: geo.size))
                }
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.15), value: model.menuRequest?.id)
    }

    private func position(_ request: MoreMenuRequest, in size: CGSize) -> CGSize {
        switch request.placement {
        case .belowTopRight:
            CGSize(width: size.width - 20 - Self.width, height: request.anchor.y + 52)
        case .atPointer:
            CGSize(
                width: min(max(request.anchor.x - Self.width / 2, 16), size.width - Self.width - 16),
                height: request.anchor.y + 8
            )
        }
    }

    private func menu(_ request: MoreMenuRequest) -> some View {
        let item = request.item
        let archived = item.archivedAt != nil
        return VStack(spacing: 0) {
            MenuRow(icon: "send", label: "Share") {
                model.menuRequest = nil
                share(title: request.titleOverride ?? item.title, content: request.contentOverride ?? item.content)
            }
            if !archived {
                MenuRow(icon: item.isPinned ? "arrow-fromLine-down" : "arrow-toLine-up",
                        label: item.isPinned ? "Remove from Top" : "Move to Top") {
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
            MenuRow(icon: "bin", label: "Delete", textColor: Palette.coral600, iconColor: Palette.coral) {
                model.requestDelete(item)
            }
        }
        .background {
            GlassCard(dark: false, radius: 12, fill: Palette.charcoal50.opacity(0.8))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black(0.04), radius: 3, y: 4)
        .hairlineShadow()
    }

    private func share(title: String, content: String) {
        let text = [title, content]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        guard !text.isEmpty else {
            model.toasts.show("Nothing to share!", isSuccess: false)
            return
        }
        presentShareSheet(text)
    }
}

private struct MenuRow: View {
    var icon: String
    var label: String
    var textColor = Palette.ocean900
    var iconColor = Palette.ocean900
    var action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ClueIcon.line(icon).icon(20, iconColor)
            Text(label)
                .font(.nunito(16, 600))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 24)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(argb: 0x0A0F2343)).frame(height: 1)
        }
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

func presentShareSheet(_ text: String) {
    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
          var top = scene.keyWindow?.rootViewController
    else { return }
    while let presented = top.presentedViewController { top = presented }
    let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    sheet.popoverPresentationController?.sourceView = top.view
    top.present(sheet, animated: true)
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
                        .background(.ultraThinMaterial.opacity(0.35))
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
                ClueIcon.item(item.icon).icon(20, dark ? .white(0.7) : Palette.primaryOcean)
                Text(preview.isEmpty ? "Untitled" : preview)
                    .font(.nunito(16, hasTitle ? 700 : 400))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 24)
            .padding(12)
            .background(GlassCard(dark: dark, radius: 16))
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
        .background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                GlassCard(dark: dark, radius: 0, fill: dark ? .white(0.08) : Palette.charcoal50.opacity(0.5))
                    .clipShape(shape)
            }
        }
        .clipShape(shape)
    }
}
