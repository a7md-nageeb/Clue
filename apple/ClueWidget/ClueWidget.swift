import AppIntents
import SwiftUI
import WidgetKit

struct ClueTimelineEntry: TimelineEntry {
  let date: Date
  let totalCount: Int
  /// The first row also holds the "All" chip, which isn't listed here.
  let chipRows: [[WidgetCategory]]
  let activeFilter: String?
  let items: [WidgetItem]
  let columns: Int
}

struct ClueTimelineProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> ClueTimelineEntry {
    previewEntry(in: context)
  }

  func snapshot(
    for configuration: ClueWidgetConfigurationIntent,
    in context: Context
  ) async -> ClueTimelineEntry {
    context.isPreview ? previewEntry(in: context) : currentEntry(for: configuration, in: context)
  }

  func timeline(
    for configuration: ClueWidgetConfigurationIntent,
    in context: Context
  ) async -> Timeline<ClueTimelineEntry> {
    let entry = currentEntry(for: configuration, in: context)
    let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
    return Timeline(entries: [entry], policy: .after(next))
  }

  private func currentEntry(
    for configuration: ClueWidgetConfigurationIntent,
    in context: Context
  ) -> ClueTimelineEntry {
    let snapshot = WidgetDataStore.loadSnapshot()
    let layout = WidgetLayout(family: context.family, size: context.displaySize)
    let activeFilter = WidgetDataStore.activeFilter(in: snapshot)
    let chipRows = layout.chipRows(
      for: WidgetDataStore.chipCategories(from: snapshot, preferred: configuration.preferredIcons),
      keeping: snapshot.categories.first(where: { $0.icon == activeFilter })
    )
    let matching = WidgetDataStore.matchingItems(from: snapshot)
    return ClueTimelineEntry(
      date: Date(),
      totalCount: snapshot.items.count,
      chipRows: chipRows,
      activeFilter: activeFilter,
      items: Array(matching.prefix(layout.itemCapacity(chipRows: chipRows.count))),
      columns: layout.columns
    )
  }

  private func previewEntry(in context: Context) -> ClueTimelineEntry {
    let items = WidgetSamples.items
    var counts: [String: Int] = [:]
    for item in items { counts[item.icon, default: 0] += 1 }
    let categories = items.map(\.icon).map { WidgetCategory(icon: $0, count: counts[$0] ?? 1) }
    let layout = WidgetLayout(family: context.family, size: context.displaySize)
    let chipRows = layout.chipRows(for: categories, keeping: nil)
    let sorted = items.filter(\.isPinned) + items.filter { !$0.isPinned }
    return ClueTimelineEntry(
      date: Date(),
      totalCount: items.count,
      chipRows: chipRows,
      activeFilter: nil,
      items: Array(sorted.prefix(layout.itemCapacity(chipRows: chipRows.count))),
      columns: layout.columns
    )
  }
}

/// Fixed metrics shared by the timeline (to decide what fits) and the view.
struct WidgetLayout {
  static let chipHeight: CGFloat = 28
  static let chipWidth: CGFloat = 48
  static let allChipWidth: CGFloat = 64
  static let chipSpacing: CGFloat = 6

  let family: WidgetFamily
  let size: CGSize

  private var medium: Bool { family == .systemMedium }

  var padding: CGFloat { medium ? 14 : 16 }
  /// Medium has no header: the chips sit at the top.
  var showsHeader: Bool { !medium }
  var headerHeight: CGFloat { 28 }
  var sectionSpacing: CGFloat { medium ? 10 : 12 }
  var rowHeight: CGFloat { medium ? 36 : 40 }
  var rowSpacing: CGFloat { medium ? 6 : 8 }
  var columns: Int { family == .systemLarge ? 1 : 2 }
  private var maxChipRows: Int { medium ? 1 : 2 }

  private var contentWidth: CGFloat { size.width - padding * 2 }

  private var chipsBesideAll: Int {
    max(0, Int((contentWidth - Self.allChipWidth) / (Self.chipWidth + Self.chipSpacing)))
  }

  private var chipsPerFullRow: Int {
    max(1, Int((contentWidth + Self.chipSpacing) / (Self.chipWidth + Self.chipSpacing)))
  }

  /// One row when everything fits beside "All", otherwise two (Medium keeps
  /// one). `selected` replaces the last visible chip when it would otherwise be cut off.
  func chipRows(for categories: [WidgetCategory], keeping selected: WidgetCategory?) -> [[WidgetCategory]] {
    let firstRow = chipsBesideAll
    let limit = categories.count <= firstRow || maxChipRows == 1 ? firstRow : firstRow + chipsPerFullRow
    var visible = Array(categories.prefix(limit))
    if let selected, !visible.contains(selected) {
      if visible.count < limit {
        visible.append(selected)
      } else if !visible.isEmpty {
        visible[visible.count - 1] = selected
      }
    }
    let second = Array(visible.dropFirst(firstRow))
    return second.isEmpty ? [Array(visible.prefix(firstRow))] : [Array(visible.prefix(firstRow)), second]
  }

  func itemCapacity(chipRows: Int) -> Int {
    let chipBlock = CGFloat(chipRows) * Self.chipHeight + CGFloat(max(0, chipRows - 1)) * Self.chipSpacing
    let header = showsHeader ? headerHeight + sectionSpacing : 0
    let available = size.height - padding * 2 - header - chipBlock - sectionSpacing
    let rows = Int((available + rowSpacing) / (rowHeight + rowSpacing))
    return max(1, rows) * columns
  }
}

struct ClueWidget: Widget {
  static let kind = "ClueWidget"

  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: Self.kind,
      intent: ClueWidgetConfigurationIntent.self,
      provider: ClueTimelineProvider()
    ) { entry in
      ClueWidgetView(entry: entry)
        .modifier(WidgetBackground())
    }
    .configurationDisplayName("Clue")
    .description("Your clues — copy at a glance.")
    .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    .contentMarginsDisabled()
  }
}

struct ClueWidgetView: View {
  let entry: ClueTimelineEntry
  @Environment(\.colorScheme) private var scheme
  @Environment(\.widgetRenderingMode) private var mode
  @Environment(\.widgetFamily) private var family

  private var theme: WidgetTheme { WidgetTheme(scheme, mode) }
  private var layout: WidgetLayout { WidgetLayout(family: family, size: .zero) }

  var body: some View {
    VStack(alignment: .leading, spacing: layout.sectionSpacing) {
      if layout.showsHeader { header }
      if WidgetDataStore.notesArePrivate {
        Link(destination: openClueURL) { PrivateNotice(theme: theme, compact: !layout.showsHeader) }
      } else {
        if entry.totalCount > 0 {
          chipBlock.privacySensitive()
        }
        itemList.privacySensitive()
      }
    }
    .padding(layout.padding)
  }

  private var header: some View {
    HStack(spacing: 8) {
      Link(destination: openClueURL) {
        if let logo = WidgetDataStore.logoImage() {
          Image(uiImage: logo)
            .resizable()
            .scaledToFit()
            .frame(height: 24)
            .widgetAccentable()
        } else {
          Text("Clue").font(.nunito(22, 700)).foregroundStyle(theme.accent)
        }
      }
      .accessibilityLabel("Open Clue")

      Spacer(minLength: 0)

      if !WidgetDataStore.notesArePrivate, entry.totalCount > 0 {
        Text("\(entry.totalCount) notes")
          .font(.nunito(13, 600))
          .foregroundStyle(theme.secondaryText)
      }
      Link(destination: URL(string: "forgotten-things://create")!) {
        Image(systemName: "plus")
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(.white)
          .frame(width: 28, height: 28)
          .background(Circle().fill(theme.plain ? Color.white.opacity(0.25) : theme.accent))
          .widgetAccentable()
      }
      .accessibilityLabel("New note")
    }
    .frame(height: layout.headerHeight)
  }

  // MARK: Chips

  private var chipBlock: some View {
    VStack(alignment: .leading, spacing: WidgetLayout.chipSpacing) {
      ForEach(Array(entry.chipRows.enumerated()), id: \.offset) { index, row in
        HStack(spacing: WidgetLayout.chipSpacing) {
          if index == 0 {
            chip(icon: nil, count: entry.totalCount)
          }
          ForEach(row, id: \.icon) { category in
            chip(icon: category.icon, count: category.count)
          }
          Spacer(minLength: 0)
        }
        .frame(height: WidgetLayout.chipHeight)
      }
    }
  }

  private func chip(icon: String?, count: Int) -> some View {
    let isSelected = entry.activeFilter == icon
    let foreground = isSelected ? Color.white : theme.primaryText
    return Button(intent: FilterCategoryIntent(icon: icon ?? "")) {
      HStack(spacing: 4) {
        if let icon {
          NoteIcon(name: icon, size: 14)
            .foregroundStyle(isSelected ? Color.white : theme.primaryText)
        } else {
          Text("All").font(.nunito(13, 700))
        }
        Text("\(count)")
          .font(.nunito(13, 600))
          .monospacedDigit()
          .minimumScaleFactor(0.7)
      }
      .foregroundStyle(foreground)
      .lineLimit(1)
      .padding(.horizontal, 6)
      .frame(
        width: icon == nil ? WidgetLayout.allChipWidth : WidgetLayout.chipWidth,
        height: WidgetLayout.chipHeight
      )
      .background {
        if isSelected {
          Capsule().fill(theme.plain ? Color.white.opacity(0.3) : theme.accent).widgetAccentable()
        } else {
          Capsule().strokeBorder(theme.chipBorder, lineWidth: 1)
        }
      }
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(
      icon.map { String(localized: "Show \(count) \(WidgetDataStore.displayName(for: $0)) items") }
        ?? String(localized: "Show all \(count) items")
    )
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  // MARK: Items

  @ViewBuilder
  private var itemList: some View {
    if entry.items.isEmpty {
      Text("No clues yet.")
        .font(.nunito(14, 500))
        .foregroundStyle(theme.secondaryText)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    } else {
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: entry.columns),
        spacing: layout.rowSpacing
      ) {
        ForEach(entry.items) { item in
          itemRow(item)
        }
      }
      .frame(maxHeight: .infinity, alignment: .top)
    }
  }

  private func itemRow(_ item: WidgetItem) -> some View {
    // Widget extensions can't write the pasteboard, so the tap opens Clue to copy.
    Link(destination: copyURL(for: item)) {
      HStack(spacing: 10) {
        NoteIcon(name: item.icon, size: 18)
          .foregroundStyle(theme.icon(item.color))
        Text(item.displayTitle)
          .font(.nunito(15, item.hasTitle ? 700 : 500))
          .foregroundStyle(theme.primaryText)
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
        CopyGlyph(theme: theme)
      }
      .padding(.horizontal, 12)
      .frame(height: layout.rowHeight)
      .noteCard(theme, radius: 12)
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .accessibilityLabel("Copy \(item.displayTitle)")
  }
}

@main
struct ClueWidgetBundle: WidgetBundle {
  var body: some Widget {
    NoteWidget()
    ClueWidget()
  }
}
