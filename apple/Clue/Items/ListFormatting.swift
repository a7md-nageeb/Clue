// Lists in the note editor, as in a chat box: "1. " or "- " at the start
// of a line starts a list, Return carries it on, and Return on an empty
// item or Backspace right after a marker ends it. Lists stay plain text,
// so copying, the widgets and sync see them as typed.
import Foundation

enum ListFormatting {
    /// The rewritten text and where the cursor goes, as character offsets.
    struct Edit {
        var text: String
        var cursor: Int
    }

    /// The change one keystroke made: `old` to `new`, with the cursor at
    /// `cursor` (a character offset into `new`) if known. nil when the
    /// keystroke needs nothing more.
    static func apply(old: String, new: String, cursor: Int?) -> Edit? {
        let old = Array(old), new = Array(new)
        if new.count == old.count + 1, let at = changedOffset(longer: new, shorter: old, hint: cursor.map { $0 - 1 }) {
            if new[at] == "\n" { return returnPressed(in: old, at: at) }
            if new[at] == " " { return spaceTyped(in: new, at: at) }
        } else if new.count == old.count - 1, let at = changedOffset(longer: old, shorter: new, hint: cursor) {
            return backspaced(in: old, at: at)
        }
        return nil
    }

    // MARK: Keystrokes

    /// Return inside a list item: the next item, or the end of the list.
    private static func returnPressed(in text: [Character], at offset: Int) -> Edit? {
        let (start, end) = lineBounds(in: text, around: offset)
        guard let marker = marker(of: text[start..<end]), offset >= start + marker.length else { return nil }
        let rest = text[(start + marker.length)..<end]
        if rest.allSatisfy(\.isWhitespace) {
            // An empty item: drop its marker and leave a plain line.
            let kept = start + marker.indent
            return Edit(text: String(text[..<kept] + text[end...]), cursor: kept)
        }
        let next = Array("\n" + marker.next)
        return Edit(text: String(text[..<offset] + next + text[offset...]), cursor: offset + next.count)
    }

    /// "* " at the start of a line shows as a bullet.
    private static func spaceTyped(in text: [Character], at offset: Int) -> Edit? {
        let (start, _) = lineBounds(in: text, around: offset)
        guard offset >= 1, text[offset - 1] == "*",
              text[start..<(offset - 1)].allSatisfy(isIndent) else { return nil }
        var text = text
        text[offset - 1] = "•"
        return Edit(text: String(text), cursor: offset + 1)
    }

    /// Backspace right after a marker removes the whole marker.
    private static func backspaced(in text: [Character], at offset: Int) -> Edit? {
        let (start, end) = lineBounds(in: text, around: offset)
        guard let marker = marker(of: text[start..<end]), offset + 1 == start + marker.length else { return nil }
        let kept = start + marker.indent
        return Edit(text: String(text[..<kept] + text[(start + marker.length)...]), cursor: kept)
    }

    // MARK: Markers

    struct Marker {
        /// Spaces before the marker, kept on the next item.
        var indent: Int
        /// Up to and including the space after the marker.
        var length: Int
        /// What the next item starts with.
        var next: String
    }

    /// "- ", "• ", "* " or a number and ". " at the start of a line. Numbers
    /// in any script count, and the next one is written in the same script,
    /// so Arabic "١. " goes on to "٢. ".
    static func marker(of line: ArraySlice<Character>) -> Marker? {
        let line = Array(line)
        let indent = line.prefix(while: isIndent).count
        let body = line[indent...]
        let prefix = String(line[..<indent])
        if let first = body.first, ["-", "•", "*"].contains(first),
           body.dropFirst().first == " " {
            return Marker(indent: indent, length: indent + 2, next: prefix + String(first) + " ")
        }
        let digits = body.prefix(while: {
            $0.unicodeScalars.count == 1 && $0.unicodeScalars.first!.properties.generalCategory == .decimalNumber
        })
        guard (1...4).contains(digits.count),
              body.dropFirst(digits.count).prefix(2).elementsEqual([".", " "]),
              let zero = zeroScalar(of: digits.first!) else { return nil }
        let value = digits.reduce(0) { $0 * 10 + $1.wholeNumberValue! }
        let next = String(value + 1).unicodeScalars
            .map { Character(Unicode.Scalar(zero + ($0.value - 48))!) }
        return Marker(indent: indent, length: indent + digits.count + 2, next: prefix + String(next) + ". ")
    }

    /// The scalar for 0 in this digit's script.
    private static func zeroScalar(of digit: Character) -> UInt32? {
        guard digit.unicodeScalars.count == 1, let value = digit.wholeNumberValue else { return nil }
        return digit.unicodeScalars.first!.value - UInt32(value)
    }

    private static func isIndent(_ c: Character) -> Bool { c == " " || c == "\t" }

    // MARK: Text

    /// Where one character was added to (or taken from) `shorter` to make
    /// `longer`: the cursor's place if it fits, else the first difference.
    private static func changedOffset(longer: [Character], shorter: [Character], hint: Int?) -> Int? {
        func fits(_ at: Int) -> Bool {
            at >= 0 && at < longer.count
                && longer[..<at] == shorter[..<at]
                && longer[(at + 1)...] == shorter[at...]
        }
        if let hint, fits(hint) { return hint }
        let first = zip(longer, shorter).prefix(while: { $0 == $1 }).count
        return fits(first) ? first : nil
    }

    /// The line holding `offset`: from after the last newline before it to
    /// the next newline at or after it.
    private static func lineBounds(in text: [Character], around offset: Int) -> (Int, Int) {
        let start = text[..<offset].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        let end = text[offset...].firstIndex(of: "\n") ?? text.count
        return (start, end)
    }
}

// MARK: Indent

#if os(iOS)
import UIKit
typealias ListPlatformView = UIView
typealias ListPlatformTextView = UITextView
typealias ListPlatformFont = UIFont
#else
import AppKit
typealias ListPlatformView = NSView
typealias ListPlatformTextView = NSTextView
typealias ListPlatformFont = NSFont
#endif
import SwiftUI

extension ListFormatting {
    /// How far a list item sits in from a plain line.
    static let itemIndent: CGFloat = 10
}

/// Sits behind the note's TextEditor and indents its list items: each item
/// moves in a little, and a long item's wrapped lines line up with its text
/// after the marker rather than under it. Only the paragraph style changes,
/// never the characters, so the note stays plain text.
struct ListIndenter {
    var text: String
    var size: CGFloat

    final class Probe: ListPlatformView {
        weak var textView: ListPlatformTextView?

        func apply() {
            if textView == nil { textView = findTextView() }
            guard let view = textView else { return }
            #if os(iOS)
            guard let storage = Optional(view.textStorage) else { return }
            #else
            guard let storage = view.textStorage else { return }
            #endif
            let string = storage.string as NSString
            guard string.length > 0 else { return }
            storage.beginEditing()
            var location = 0
            while location < string.length {
                let line = string.paragraphRange(for: NSRange(location: location, length: 0))
                defer { location = NSMaxRange(line) }
                let body = string.substring(with: line)
                let marker = ListFormatting.marker(of: ArraySlice(Array(body.trimmingCharacters(in: .newlines))))
                let current = storage.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle
                let style = (current?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                var first: CGFloat = 0, rest: CGFloat = 0
                if let marker {
                    let prefix = (body as NSString).substring(to: min(marker.length, (body as NSString).length))
                    let font = storage.attribute(.font, at: line.location, effectiveRange: nil) as? ListPlatformFont
                    let width = (prefix as NSString).size(withAttributes: font.map { [.font: $0] } ?? [:]).width
                    first = ListFormatting.itemIndent
                    rest = ListFormatting.itemIndent + ceil(width)
                }
                guard style.firstLineHeadIndent != first || style.headIndent != rest else { continue }
                style.firstLineHeadIndent = first
                style.headIndent = rest
                storage.addAttribute(.paragraphStyle, value: style, range: line)
            }
            storage.endEditing()
            // New typing on a plain line shouldn't pick up an item's indent.
            #if os(iOS)
            if let style = view.typingAttributes[.paragraphStyle] as? NSParagraphStyle,
               let caret = view.selectedTextRange?.start {
                let at = view.offset(from: view.beginningOfDocument, to: caret)
                if at <= string.length {
                    let line = string.paragraphRange(for: NSRange(location: min(at, max(string.length - 1, 0)), length: 0))
                    if let real = storage.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle,
                       real != style {
                        view.typingAttributes[.paragraphStyle] = real
                    }
                }
            }
            #endif
        }

        /// The TextEditor's text view: a sibling of this view, found from the nearest shared parent.
        private func findTextView() -> ListPlatformTextView? {
            var node: ListPlatformView? = superview
            for _ in 0..<6 {
                guard let current = node else { return nil }
                if let found = Self.search(current) { return found }
                node = current.superview
            }
            return nil
        }

        private static func search(_ view: ListPlatformView) -> ListPlatformTextView? {
            if let tv = view as? ListPlatformTextView { return tv }
            for sub in view.subviews { if let tv = search(sub) { return tv } }
            return nil
        }
    }
}

#if os(iOS)
extension ListIndenter: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe {
        let v = Probe(); v.isUserInteractionEnabled = false; v.backgroundColor = .clear; return v
    }
    func updateUIView(_ view: Probe, context: Context) {
        DispatchQueue.main.async { view.apply() }
    }
}
#else
extension ListIndenter: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {
        DispatchQueue.main.async { view.apply() }
    }
}
#endif
