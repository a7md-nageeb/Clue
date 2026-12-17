// Icon colors (docs/native-migration/icon-colors.md): Hewar color tokens
// and the row of color dots used in Choose Icon and the long-press menu.
import ClueKit
import SwiftUI

extension Palette {
    // Hewar steps used by the icon colors, alongside the ones in Theme.swift.
    static let coral400 = coral
    static let coral900 = Color(argb: 0xFF551010)
    static let yellow50 = Color(argb: 0xFFFFFBED)
    static let yellow300 = Color(argb: 0xFFFFE472)
    static let yellow400 = yellow
    static let yellow600 = Color(argb: 0xFFBB9E24)
    static let yellow900 = Color(argb: 0xFF554504)
    static let green50 = Color(argb: 0xFFEEFFF3)
    static let green600 = green
    static let green700 = Color(argb: 0xFF1BA546)
    static let green900 = Color(argb: 0xFF046121)
    static let lilac50 = Color(argb: 0xFFF5F3FF)
    static let lilac400 = Color(argb: 0xFF796AD1)
    static let lilac900 = Color(argb: 0xFF1D173F)

    /// A note's icon. Pale colors use a deeper step on the light background.
    static func iconColor(_ color: IconColor, dark: Bool) -> Color {
        switch color {
        case .grey: dark ? charcoal100 : charcoal500
        case .blue: ocean300
        case .red: coral400
        case .yellow: dark ? yellow400 : yellow300
        case .green: dark ? green600 : green700
        case .purple: lilac400
        }
    }

    /// The tile behind a colored icon.
    static func iconTile(_ color: IconColor, dark: Bool) -> Color {
        switch color {
        case .grey: dark ? charcoal700 : charcoal100
        case .blue: dark ? ocean900 : ocean50
        case .red: dark ? coral900 : coral50
        case .yellow: dark ? yellow900 : yellow50
        case .green: dark ? green900 : green50
        case .purple: dark ? lilac900 : lilac50
        }
    }
}

/// Five color dots with their names; the picked one is ringed and its name
/// bold in its color.
struct IconColorDots: View {
    /// Nil when no color is picked (the color filter before one is chosen).
    var selected: IconColor?
    var dark: Bool
    var dotSize: CGFloat = 24
    /// When given, an "All" option comes first and is picked when `selected` is nil.
    /// Without it (picking a note's color), Default isn't shown: nothing is
    /// picked, and tapping the picked color again goes back to Default.
    var onAll: (() -> Void)? = nil
    /// Each option on its own tile, like the icon grid (the color filter and
    /// Choose Icon); otherwise bare dots (the long-press menu).
    var tiles = false
    /// Off for a bare row of dots, like the more menu's.
    var showNames = true
    /// The names' size; the more menu uses smaller ones.
    var nameSize: CGFloat = 11
    var onSelect: (IconColor) -> Void

    var body: some View {
        HStack(spacing: tiles ? 8 : 0) {
            if let onAll {
                let ink = dark ? Color.white : Palette.charcoal900
                option(
                    name: String(localized: "All"), isSelected: selected == nil, ring: ink, label: ink,
                    dot: nil, action: onAll
                )
                .accessibilityLabel("All colors")
            }
            ForEach(IconColor.choices) { color in
                let tint = Palette.iconColor(color, dark: dark)
                option(
                    name: color.localizedName, isSelected: color == selected, ring: tint, label: tint,
                    dot: AnyShapeStyle(tint),
                    // Picking a note's color: the x says tapping it again clears it.
                    clears: onAll == nil && color == selected,
                    xColor: ClearMark.color(on: color, dark: dark),
                    action: { onSelect(onAll == nil && color == selected ? .grey : color) }
                )
            }
        }
    }

    private func option(
        name: String, isSelected: Bool, ring: Color, label: Color, dot: AnyShapeStyle?,
        clears: Bool = false, xColor: Color = .white, action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 4) {
            // No fill (All): an empty ring, for "no color picked".
            Circle()
                .fill(dot ?? AnyShapeStyle(Color.clear))
                .overlay {
                    if dot == nil {
                        Circle().strokeBorder(dark ? Color.white(0.38) : Palette.charcoal300, lineWidth: 2)
                    }
                }
                .overlay {
                    if clears {
                        Image(systemName: "xmark")
                            .font(.system(size: dotSize * 0.42, weight: .heavy))
                            .foregroundStyle(xColor)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: dotSize, height: dotSize)
                .padding(tiles ? 0 : 3)
                .overlay(Circle().strokeBorder(isSelected && !tiles ? ring : .clear, lineWidth: 2))
            if showNames {
            Text(name)
                .font(.nunito(nameSize, isSelected ? 800 : 500))
                .foregroundStyle(isSelected ? label : (dark ? .white(0.6) : Palette.charcoal500))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: !tiles, vertical: false)
            }
        }
        .padding(.vertical, tiles ? 10 : 0)
        .padding(.horizontal, tiles ? 2 : 0)
        .frame(maxWidth: .infinity)
        // The picked tile gets a light wash and a border in its color. Both
        // sit inside the glass so they draw over it.
        .background {
            if tiles && isSelected {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                shape.fill(ring.opacity(dark ? 0.2 : 0.12))
                    .overlay(shape.strokeBorder(ring, lineWidth: 1.5))
            }
        }
        // Tiles are Liquid Glass buttons.
        .modifier(GlassTile(isOn: tiles, radius: 14))
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.selection()
            action()
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityHint(clears ? String(localized: "Tap again to go back to Default") : "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The small x on a picked color, which clears it back to Default.
enum ClearMark {
    /// White, except on light-mode yellow, where white wouldn't show.
    static func color(on color: IconColor, dark: Bool) -> Color {
        color == .yellow && !dark ? Palette.charcoal900.opacity(0.7) : .white
    }
}

/// A Liquid Glass button tile (the color tiles and Choose Icon's icons).
struct GlassTile: ViewModifier {
    var isOn = true
    var radius: CGFloat
    func body(content: Content) -> some View {
        if isOn { content.glassRect(radius, interactive: true) } else { content }
    }
}
