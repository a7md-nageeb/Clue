// The Small widget: one note, picked in Edit Widget, tap to copy.
import AppIntents
import SwiftUI
import WidgetKit

struct NoteWidgetEntry: TimelineEntry {
  let date: Date
  let item: WidgetItem?
}

struct NoteWidgetProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> NoteWidgetEntry {
    NoteWidgetEntry(date: Date(), item: WidgetSamples.items[1])
  }

  func snapshot(for configuration: NoteWidgetConfigurationIntent, in context: Context) async -> NoteWidgetEntry {
    context.isPreview ? placeholder(in: context) : entry(for: configuration)
  }

  func timeline(for configuration: NoteWidgetConfigurationIntent, in context: Context) async -> Timeline<NoteWidgetEntry> {
    Timeline(entries: [entry(for: configuration)], policy: .never)
  }

  /// The picked note, or the first pinned note (then the first note) when
  /// none is picked or the picked one is gone.
  private func entry(for configuration: NoteWidgetConfigurationIntent) -> NoteWidgetEntry {
    let items = WidgetDataStore.loadSnapshot().items
    let picked = configuration.note.flatMap { note in items.first(where: { $0.id == note.id }) }
    let fallback = items.first(where: \.isPinned) ?? items.first
    return NoteWidgetEntry(date: Date(), item: picked ?? fallback)
  }
}

struct NoteWidget: Widget {
  static let kind = "ClueNoteWidget"

  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: Self.kind, intent: NoteWidgetConfigurationIntent.self, provider: NoteWidgetProvider()) { entry in
      NoteWidgetView(entry: entry).modifier(WidgetBackground())
    }
    .configurationDisplayName("Clue Note")
    .description("One forgotten thing, a tap away from copying.")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}

struct NoteWidgetView: View {
  let entry: NoteWidgetEntry
  @Environment(\.colorScheme) private var scheme
  @Environment(\.widgetRenderingMode) private var mode

  var body: some View {
    let theme = WidgetTheme(scheme, mode)
    Group {
      if WidgetDataStore.notesArePrivate {
        PrivateNotice(theme: theme, compact: true)
          .widgetURL(openClueURL)
      } else if let item = entry.item {
        note(item, theme)
          .widgetURL(copyURL(for: item))
      } else {
        Text("No forgotten things yet.")
          .font(.nunito(14, 500))
          .foregroundStyle(theme.secondaryText)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .widgetURL(openClueURL)
      }
    }
    .padding(14)
  }

  private func note(_ item: WidgetItem, _ theme: WidgetTheme) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top) {
        NoteIcon(name: item.icon, size: 22)
          .foregroundStyle(theme.accent)
          .frame(width: 40, height: 40)
          .noteCard(theme, radius: 12)
        Spacer(minLength: 0)
        if item.isPinned {
          Image(systemName: "pin.fill")
            .font(.system(size: 11, weight: .semibold))
            .rotationEffect(.degrees(45))
            .foregroundStyle(theme.secondaryText)
            .padding(.top, 4)
        }
      }
      Spacer(minLength: 8)
      VStack(alignment: .leading, spacing: 2) {
        if item.hasTitle {
          Text(item.displayTitle)
            .font(.nunito(13, 700))
            .foregroundStyle(theme.secondaryText)
            .lineLimit(1)
        }
        Text(item.content.isEmpty ? item.displayTitle : item.content)
          .font(.nunito(item.hasTitle ? 17 : 16, 700))
          .foregroundStyle(theme.primaryText)
          .lineLimit(item.hasTitle ? 2 : 3)
          .minimumScaleFactor(0.8)
          .privacySensitive()
      }
      Spacer(minLength: 8)
      HStack(spacing: 6) {
        CopyGlyph(theme: theme, size: 14)
        Text("Tap to copy")
          .font(.nunito(12, 600))
          .foregroundStyle(theme.secondaryText)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("Copy \(item.displayTitle)")
  }
}

// MARK: Edit Widget

struct NoteWidgetConfigurationIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "Clue Note"
  static var description: IntentDescription = "Choose the note to show."

  @Parameter(title: "Note")
  var note: WidgetNoteEntity?
}

struct WidgetNoteEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Note"
  static var defaultQuery = WidgetNoteQuery()

  let id: String
  let title: String
  let icon: String

  init(_ item: WidgetItem) {
    id = item.id
    title = item.displayTitle
    icon = item.icon
  }

  var displayRepresentation: DisplayRepresentation {
    let image = WidgetDataStore.iconData(named: icon).map { DisplayRepresentation.Image(data: $0, isTemplate: true) }
    return DisplayRepresentation(title: "\(title)", image: image)
  }
}

struct WidgetNoteQuery: EntityStringQuery {
  func entities(for identifiers: [WidgetNoteEntity.ID]) async throws -> [WidgetNoteEntity] {
    let items = WidgetDataStore.loadSnapshot().items
    return identifiers.compactMap { id in items.first(where: { $0.id == id }).map(WidgetNoteEntity.init) }
  }

  func entities(matching string: String) async throws -> [WidgetNoteEntity] {
    WidgetDataStore.loadSnapshot().items
      .filter { $0.displayTitle.localizedCaseInsensitiveContains(string) || $0.content.localizedCaseInsensitiveContains(string) }
      .map(WidgetNoteEntity.init)
  }

  func suggestedEntities() async throws -> [WidgetNoteEntity] {
    let items = WidgetDataStore.loadSnapshot().items
    return (items.filter(\.isPinned) + items.filter { !$0.isPinned }).map(WidgetNoteEntity.init)
  }
}
