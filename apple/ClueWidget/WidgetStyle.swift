// The app's look for widgets: Nunito, the raised note cards and the app's
// background colors, with plain versions for the tinted and clear styles.
import SwiftUI
import WidgetKit

extension Font {
  /// Nunito, bundled with this extension (UIAppFonts). 400, 500 or 700.
  /// Arabic letters come from Rubik at the same weight.
  static func nunito(_ size: CGFloat, _ weight: Int = 400) -> Font {
    let name = switch weight {
    case ..<500: "Nunito-Regular"
    case 500..<600: "Nunito-Medium"
    default: "Nunito-Bold"
    }
    let rubik = CTFontDescriptorCreateWithAttributes([
      kCTFontFamilyNameAttribute: "Rubik",
      kCTFontVariationAttribute: [0x7767_6874: Double(min(max(weight, 300), 900))],
    ] as CFDictionary)
    let descriptor = CTFontDescriptorCreateWithAttributes([
      kCTFontNameAttribute: name,
      kCTFontCascadeListAttribute: [rubik],
    ] as CFDictionary)
    return Font(CTFontCreateWithFontDescriptor(descriptor, size, nil))
  }
}

struct WidgetTheme {
  let dark: Bool
  /// Tinted or clear home screen: the system colors everything, so cards
  /// drop their fills and shadows and icons take the accent.
  let plain: Bool

  init(_ scheme: ColorScheme, _ mode: WidgetRenderingMode) {
    dark = scheme == .dark
    plain = mode != .fullColor
  }

  var accent: Color { Color(uiColor: WidgetPalette.ocean300) }

  /// A note's icon color, the same Hewar steps as Palette.iconColor in the
  /// app. Tinted home screens color everything themselves.
  func icon(_ stored: String?) -> Color {
    func rgb(_ value: UInt32) -> Color {
      Color(red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
    switch stored {
    case "red": return rgb(0xFF6464)
    case "yellow": return rgb(dark ? 0xFFDC49 : 0xFFE472)
    case "green": return rgb(dark ? 0x2CC75C : 0x1BA546)
    case "purple": return rgb(0x796AD1)
    case "blue": return accent
    default: return rgb(dark ? 0xE5E5E8 : 0x5C5C5E)
    }
  }
  var primaryText: Color { plain || dark ? .white : Color(uiColor: WidgetPalette.ocean900) }
  var secondaryText: Color {
    plain ? .white.opacity(0.6) : dark ? .white.opacity(0.6) : Color(uiColor: WidgetPalette.charcoal500)
  }
  var background: Color {
    dark ? Color(uiColor: WidgetPalette.charcoal900) : Color(uiColor: WidgetPalette.charcoal50)
  }
  var chipBorder: Color {
    plain ? .white.opacity(0.25) : dark ? .white.opacity(0.12) : .black.opacity(0.08)
  }
}

extension View {
  /// The app's raised note card: a soft top-lit gradient, a hairline rim and a small shadow.
  func noteCard(_ theme: WidgetTheme, radius: CGFloat = 14) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    return background {
      if theme.plain {
        shape.fill(.white.opacity(0.12))
      } else {
        shape
          .fill(LinearGradient(
            colors: theme.dark
              ? [Color(white: 0.2), Color(white: 0.163)]
              : [.white, Color(red: 0.976, green: 0.976, blue: 0.984)],
            startPoint: .top, endPoint: .bottom
          ))
          .overlay(
            shape.strokeBorder(
              LinearGradient(
                colors: theme.dark
                  ? [.white.opacity(0.14), .white.opacity(0.04)]
                  : [.white, .black.opacity(0.06)],
                startPoint: .top, endPoint: .bottom
              ),
              lineWidth: 1
            )
          )
          .shadow(color: .black.opacity(theme.dark ? 0.35 : 0.06), radius: 6, y: 3)
          .shadow(color: .black.opacity(theme.dark ? 0.3 : 0.05), radius: 1, y: 0.5)
      }
    }
  }
}

/// A note icon from the app's catalog, tinted, taking the accent in tinted mode.
struct NoteIcon: View {
  let name: String
  let size: CGFloat

  var body: some View {
    Group {
      if let image = WidgetDataStore.iconImage(named: name) {
        Image(uiImage: image)
          .renderingMode(.template)
          .resizable()
          .scaledToFit()
      } else {
        Image(systemName: "note.text")
          .font(.system(size: size - 3, weight: .medium))
      }
    }
    .frame(width: size, height: size)
    .widgetAccentable()
  }
}

struct CopyGlyph: View {
  let theme: WidgetTheme
  var size: CGFloat = 18

  var body: some View {
    Group {
      if let copy = WidgetDataStore.copyImage() {
        Image(uiImage: copy).renderingMode(.template).resizable().scaledToFit()
      } else {
        Image(systemName: "square.on.square").font(.system(size: size - 4))
      }
    }
    .frame(width: size, height: size)
    .foregroundStyle(theme.secondaryText)
  }
}

struct WidgetBackground: ViewModifier {
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    content.containerBackground(for: .widget) {
      scheme == .dark ? Color(uiColor: WidgetPalette.charcoal900) : Color(uiColor: WidgetPalette.charcoal50)
    }
  }
}

/// Shown while notes are hidden (signed out, or app lock on).
struct PrivateNotice: View {
  let theme: WidgetTheme
  var compact = false

  var body: some View {
    VStack(spacing: 8) {
      Image(systemName: "lock.fill")
        .font(.system(size: compact ? 18 : 22, weight: .semibold))
        .foregroundStyle(theme.accent)
        .widgetAccentable()
      Text("Open Clue to view notes")
        .font(.nunito(compact ? 13 : 15, 700))
        .foregroundStyle(theme.primaryText)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

func copyURL(for item: WidgetItem) -> URL {
  var components = URLComponents()
  components.scheme = "forgotten-things"
  components.host = "copy"
  components.queryItems = [URLQueryItem(name: "id", value: item.id)]
  return components.url ?? URL(string: "forgotten-things://copy")!
}

let openClueURL = URL(string: "forgotten-things://open")!

enum WidgetSamples {
  static let items = [
    WidgetItem(id: "1", title: "Hotel Room Number", content: "412", icon: "bed", isPinned: false, hasTitle: true, displayTitle: "Hotel Room Number"),
    WidgetItem(id: "2", title: "Parking spot", content: "Level B2, row 14", icon: "car", isPinned: true, hasTitle: true, displayTitle: "Parking spot"),
    WidgetItem(id: "3", title: "ID Number", content: "A18422", icon: "person-square", isPinned: false, hasTitle: true, displayTitle: "ID Number"),
    WidgetItem(id: "4", title: "", content: "040323624", icon: "phone", isPinned: false, hasTitle: false, displayTitle: "040323624"),
    WidgetItem(id: "5", title: "Wi-Fi password", content: "sunny-garden-42", icon: "wifi", isPinned: false, hasTitle: true, displayTitle: "Wi-Fi password"),
  ]
}
