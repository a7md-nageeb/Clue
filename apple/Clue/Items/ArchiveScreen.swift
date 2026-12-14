// The archive, plus the pinned page header both it and settings use.
import ClueKit
import SwiftUI

/// A scrolling page with the frosted title header pinned on top. The
/// header's bottom border fades in over the first 40 pt of scrolling.
struct GlassPage<Content: View>: View {
    var title: LocalizedStringKey
    /// Header padding below the safe area, and below the title row.
    var headerTop: CGFloat
    var headerBottom: CGFloat
    /// Space above the content, below the safe area.
    var contentTop: CGFloat
    @ViewBuilder var content: Content

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.popPage) private var popPage
    @State private var offset: CGFloat = 0

    var body: some View {
        let dark = scheme == .dark
        #if os(iOS)
        // The system bar: its back button, the edge swipe and the blur under
        // it as the page scrolls. Our header's height comes off the top space.
        ScrollView {
            content
                .padding(.horizontal, 20)
                .padding(.top, max(contentTop - headerTop - 48 - headerBottom, 8))
                .padding(.bottom, 32)
        }
        .scrollIndicators(.never)
        .background((dark ? Palette.darkSurface : Palette.charcoal50).ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(.nunito(17, 700))
                    .foregroundStyle(dark ? .white : Palette.charcoal900)
            }
        }
        #else
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            ZStack(alignment: .top) {
                ScrollView {
                    content
                        .padding(.horizontal, 20)
                        .padding(.top, top + contentTop)
                        .padding(.bottom, 32 + geo.safeAreaInsets.bottom)
                }
                .scrollIndicators(.never)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                    offset = y
                }

                header(dark: dark, top: top)
            }
            .ignoresSafeArea()
        }
        .background((dark ? Palette.darkSurface : Palette.charcoal50).ignoresSafeArea())
        .hiddenNavigationBar()
        #endif
    }

    private func header(dark: Bool, top: CGFloat) -> some View {
        let raw = offset <= 0 ? 0 : min(offset / 40, 1)
        let border = raw < 0.08 ? 0 : raw
        return HStack(spacing: 0) {
            SecondaryButton(action: { dismiss.page(popPage) }) {
                ClueIcon.line("arrow-left").icon(24, dark ? .white : Palette.charcoal900)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .frame(width: 48, height: 48)
            Text(title)
                .font(.nunito(24, 700))
                .tracking(-0.06)
                .foregroundStyle(dark ? .white : Palette.charcoal900)
                .frame(maxWidth: .infinity)
            Color.clear.frame(width: 48, height: 48)
        }
        .padding(EdgeInsets(top: top + headerTop, leading: 20, bottom: headerBottom, trailing: 20))
        .background {
            // Clear over the page until the content scrolls under it, then
            // a blurred, page-tinted bar with a hairline, like the home header.
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                (dark ? Palette.darkSurface : Palette.charcoal50).opacity(0.5)
            }
            .opacity(raw)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Palette.charcoal200.opacity((dark ? 0.2 : 1) * border))
                    .frame(height: 0.5)
            }
        }
    }
}

struct ArchiveScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var notes: [Item]?
    @State private var openSwipeId: String?

    var body: some View {
        let dark = scheme == .dark
        GlassPage(
            // Its own key: "Archive" is the menu action, which Arabic words differently.
            title: LocalizedStringKey(String(localized: "archive.pageTitle", defaultValue: "Archive")), headerTop: 12, headerBottom: 20, contentTop: notes?.isEmpty == true ? 80 : 96) {
            if let notes {
                if notes.isEmpty {
                    emptyState(dark: dark)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(notes) { note in
                            NoteRow(
                                note: note,
                                dark: dark,
                                textSizeIndex: model.noteTextSizeIndex,
                                pageKey: 0,
                                isOpen: openSwipeId == note.id,
                                onOpenChanged: { open in
                                    openSwipeId = open ? note.id : (openSwipeId == note.id ? nil : openSwipeId)
                                },
                                onTap: {
                                    if openSwipeId == note.id { openSwipeId = nil } else { model.path.append(.detail(note)) }
                                },
                                onLongPress: { frame in
                                    openSwipeId = nil
                                    Haptics.menuOpen()
                                    model.menuRequest = MoreMenuRequest(
                                        item: note, source: frame,
                                        lifted: AnyView(NoteCardFace(note: note, dark: dark, textSizeIndex: model.noteTextSizeIndex, archived: true))
                                    )
                                },
                                onCopy: {},
                                onArchive: { Task { await model.toggleArchived(note) } },
                                onDelete: { model.requestDelete(note) },
                                archived: true
                            )
                        }
                    }
                }
            }
        }
        .task(id: model.userId) { await observe() }
    }

    private func emptyState(dark: Bool) -> some View {
        VStack(spacing: 0) {
            ClueIcon.line("archive").icon(48, dark ? .white(0.6) : Palette.primaryOcean)
            Text("Nothing archived yet")
                .font(.nunito(18, 700))
                .tracking(-0.045)
                .foregroundStyle(dark ? .white : Palette.ocean900)
                .padding(.top, 16)
            Text("Archived notes stay here until you move them back")
                .font(.nunito(16))
                .multilineTextAlignment(.center)
                .foregroundStyle(dark ? .white(0.6) : Palette.ocean900.opacity(0.6))
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
    }

    private func observe() async {
        let userId = model.userId
        do {
            for try await page in model.store.observe({ db in try Item.archived(userId: userId).fetchAll(db) }) {
                notes = page
            }
        } catch {}
    }
}
