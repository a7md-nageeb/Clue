#!/usr/bin/env python3
"""Turns icon-tags.json into the icon search data for both apps.

icon-tags.json is the one place to edit icon names and tags. An icon marked
"hidden" stays in both apps (notes that already use it still show it) but the
picker, its search and its suggestions leave it out. "tags" are ours
and weigh most; "keywords" come from the icon pack's Figma file (each
component's description) and only help find words the tags don't cover. Run this from
the repository root after changing it:

    python3 docs/native-migration/generate_icon_tags.py

It writes apple/ClueKit/Sources/ClueKit/IconTags.swift,
android-native/core/src/main/kotlin/com/forgottenthings/clue/core/IconTags.kt,
and windows-native/Clue.Core/IconTags.cs,
all apps' IconCatalog and IconRenames (from icon-renames.json), and turns icon-search-cases.json into the test cases the apps' IconSearchTests
run.
"""
import json
import pathlib

root = pathlib.Path(__file__).resolve().parents[2]
source = root / "docs/native-migration/icon-tags.json"
entries = json.loads(source.read_text(encoding="utf-8"))

# The icon picker's groups, in the order its tabs show them.
group_order = [
    "Passwords & codes", "Money & cards", "Travel", "Home & places", "Health",
    "Shopping", "Work & study", "Devices", "Food", "Nature", "People",
    "Symbols", "Arrows & shapes", "Brands",
]

for icon, entry in entries.items():
    assert entry["name"].strip(), f"{icon}: empty name"
    assert entry["tags"], f"{icon}: no tags"
    assert entry.get("group") in group_order, f"{icon}: unknown group {entry.get('group')!r}"


def sort_key(icon: str):
    # By readable name, with an "(alt)" variant right after its main icon.
    name = entries[icon]["name"]
    return (name.removesuffix(" (alt)").lower(), name.endswith("(alt)"), icon)


hidden = sorted(i for i, e in entries.items() if e.get("hidden"))

# Every icon each app ships, hidden ones included, for drawing notes' icons.
catalog_groups = [
    (g, sorted((i for i, e in entries.items() if e["group"] == g), key=sort_key))
    for g in group_order
]
# The picker's groups: the same without the hidden icons.
groups = [(g, [i for i in ids if not entries[i].get("hidden")]) for g, ids in catalog_groups]


def literal(text: str) -> str:
    # JSON string escaping is valid in both Swift and Kotlin for these strings,
    # apart from `$`, which Kotlin would read as a template.
    return json.dumps(text, ensure_ascii=False)


header = "Generated from docs/native-migration/icon-tags.json by generate_icon_tags.py. Do not edit."

swift_rows = "\n".join(
    f"        IconEntry(id: {literal(icon)}, name: {literal(e['name'])}, tags: [{', '.join(literal(t) for t in e['tags'])}], keywords: [{', '.join(literal(t) for t in e.get('keywords', []))}]),"
    for icon, e in entries.items()
)
swift_groups = "\n".join(
    f"        ({literal(g)}, [{', '.join(literal(i) for i in ids)}]),"
    for g, ids in groups
)
(root / "apple/ClueKit/Sources/ClueKit/IconTags.swift").write_text(
    f"""// {header}
/// Every icon's readable name and search tags, in the icon catalog's order.
public enum IconTags {{
    public static let entries: [IconEntry] = [
{swift_rows}
    ]

    /// The icon picker's groups, in tab order. Each shown icon is in exactly one.
    public static let groups: [(name: String, icons: [String])] = [
{swift_groups}
    ]

    /// Icons the picker, its search and its suggestions leave out. Notes that
    /// already use one still show it.
    public static let hidden: Set<String> = [{', '.join(literal(i) for i in hidden)}]

    /// The icons the picker offers, for its search and suggestions.
    public static let pickerEntries: [IconEntry] = entries.filter {{ !hidden.contains($0.id) }}
}}
""",
    encoding="utf-8",
)


def kotlin(text: str) -> str:
    return literal(text).replace("$", "\\$")


# One function per 100 icons: a single list this long would pass the JVM's
# 64 KB method limit.
items = list(entries.items())
chunks = [items[i:i + 100] for i in range(0, len(items), 100)]
kotlin_parts = "\n\n".join(
    f"    private fun part{n}() = listOf(\n"
    + "\n".join(
        f"        IconEntry({kotlin(icon)}, {kotlin(e['name'])}, listOf({', '.join(kotlin(t) for t in e['tags'])}), listOf({', '.join(kotlin(t) for t in e.get('keywords', []))})),"
        for icon, e in chunk
    )
    + "\n    )"
    for n, chunk in enumerate(chunks)
)
kotlin_groups = "\n".join(
    f"            {kotlin(g)} to listOf({', '.join(kotlin(i) for i in ids)}),"
    for g, ids in groups
)
kotlin_join = " + ".join(f"part{n}()" for n in range(len(chunks)))
(root / "android-native/core/src/main/kotlin/com/forgottenthings/clue/core/IconTags.kt").write_text(
    f"""// {header}
package com.forgottenthings.clue.core

/** Every icon's readable name and search tags, in the icon catalog's order. */
object IconTags {{
    val entries: List<IconEntry> by lazy {{ {kotlin_join} }}

    /** The icon picker's groups, in tab order. Each shown icon is in exactly one. */
    val groups: List<Pair<String, List<String>>> by lazy {{
        listOf(
{kotlin_groups}
        )
    }}

    /** Icons the picker, its search and its suggestions leave out. Notes that already use one still show it. */
    val hidden: Set<String> by lazy {{ hashSetOf({', '.join(kotlin(i) for i in hidden)}) }}

    /** The icons the picker offers, for its search and suggestions. */
    val pickerEntries: List<IconEntry> by lazy {{ entries.filter {{ it.id !in hidden }} }}

{kotlin_parts}
}}
""",
    encoding="utf-8",
)

csharp_rows = "\n".join(
    f"        new({literal(icon)}, {literal(e['name'])}, [{', '.join(literal(t) for t in e['tags'])}], [{', '.join(literal(t) for t in e.get('keywords', []))}]),"
    for icon, e in entries.items()
)
csharp_groups = "\n".join(
    f"        ({literal(g)}, [{', '.join(literal(i) for i in ids)}]),"
    for g, ids in groups
)
(root / "windows-native/Clue.Core/IconTags.cs").write_text(
    f"""// {header}
namespace Clue.Core;

/// <summary>Every icon's readable name and search tags, in the icon catalog's order.</summary>
public static class IconTags
{{
    public static readonly IconEntry[] Entries =
    [
{csharp_rows}
    ];

    /// <summary>The icon picker's groups, in tab order. Each shown icon is in exactly one.</summary>
    public static readonly (string Name, string[] Icons)[] Groups =
    [
{csharp_groups}
    ];

    /// <summary>Icons the picker, its search and its suggestions leave out. Notes that already use one still show it.</summary>
    public static readonly HashSet<string> Hidden = [{', '.join(literal(i) for i in hidden)}];

    /// <summary>The icons the picker offers, for its search and suggestions.</summary>
    public static readonly IconEntry[] PickerEntries = Entries.Where(e => !Hidden.Contains(e.Id)).ToArray();
}}
""",
    encoding="utf-8",
)

# Icon renames: notes keep the name they were saved with, and the apps draw
# the icon that replaced it. icon-renames.json maps every name an earlier
# version of the icon pack used to the icon that took its place.
renames = json.loads((root / "docs/native-migration/icon-renames.json").read_text(encoding="utf-8"))
for old_name, new_name in renames.items():
    assert new_name in entries, f"rename {old_name!r}: unknown icon {new_name}"
    assert old_name not in entries, f"rename {old_name!r}: still an icon of its own"
rename_header = "Generated from docs/native-migration/icon-renames.json by generate_icon_tags.py. Do not edit."

swift_renames = "\n".join(f"        {literal(o)}: {literal(n)}," for o, n in renames.items())
(root / "apple/ClueKit/Sources/ClueKit/IconRenames.swift").write_text(
    f"""// {rename_header}
/// Icon names from earlier versions of the icon pack, and the icon each became.
public enum IconRenames {{
    /// The icon to draw for a name a note was saved with: its new name if the
    /// pack renamed it, otherwise the name itself.
    public static func current(_ name: String) -> String {{ map[name] ?? name }}

    public static func current(_ name: String?) -> String? {{ name.map(current) }}

    /// `icon` and every earlier name that now draws it, for finding the
    /// notes saved under any of them.
    public static func names(_ icon: String) -> [String] {{ [icon] + (earlier[icon] ?? []) }}

    private static let earlier: [String: [String]] = Dictionary(grouping: map.keys.sorted(), by: {{ map[$0]! }})

    /// Every renamed name and its new icon (the widget, which can't link
    /// ClueKit, reads it from the snapshot).
    public static let map: [String: String] = [
{swift_renames}
    ]
}}
""",
    encoding="utf-8",
)

kotlin_renames = "\n".join(f"        {kotlin(o)} to {kotlin(n)}," for o, n in renames.items())
(root / "android-native/core/src/main/kotlin/com/forgottenthings/clue/core/IconRenames.kt").write_text(
    f"""// {rename_header}
package com.forgottenthings.clue.core

/** Icon names from earlier versions of the icon pack, and the icon each became. */
object IconRenames {{
    /**
     * The icon to draw for a name a note was saved with: its new name if the
     * pack renamed it, otherwise the name itself.
     */
    fun current(name: String): String = map[name] ?: name

    /** `icon` and every earlier name that now draws it, for finding the notes saved under any of them. */
    fun names(icon: String): List<String> = listOf(icon) + (earlier[icon] ?: emptyList())

    private val earlier: Map<String, List<String>> by lazy {{ map.keys.sorted().groupBy {{ map.getValue(it) }} }}

    private val map: Map<String, String> by lazy {{ hashMapOf(
{kotlin_renames}
    ) }}
}}
""",
    encoding="utf-8",
)

csharp_renames = "\n".join(f"        [{literal(o)}] = {literal(n)}," for o, n in renames.items())
(root / "windows-native/Clue.Core/IconRenames.cs").write_text(
    f"""// {rename_header}
#nullable disable
namespace Clue.Core;

/// <summary>Icon names from earlier versions of the icon pack, and the icon each became.</summary>
public static class IconRenames
{{
    /// <summary>The icon to draw for a name a note was saved with: its new name if the pack renamed it, otherwise the name itself.</summary>
    public static string Current(string name) => Map.TryGetValue(name, out var current) ? current : name;

    /// <summary>`icon` and every earlier name that now draws it, for finding the notes saved under any of them.</summary>
    public static List<string> Names(string icon)
    {{
        var names = new List<string> {{ icon }};
        if (Earlier.TryGetValue(icon, out var old) && old is not null) names.AddRange(old);
        return names;
    }}

    public static readonly Dictionary<string, string> Map = new()
    {{
{csharp_renames}
    }};

    private static readonly Dictionary<string, List<string>> Earlier =
        Map.Keys.OrderBy(k => k).GroupBy(k => Map[k]).ToDictionary(g => g.Key, g => g.ToList());
}}
""",
    encoding="utf-8",
)

# The icons each app ships, hidden ones included, in tab order.
catalog_header = "Generated from docs/native-migration/icon-tags.json by generate_icon_tags.py. Do not edit."
swift_catalog = "\n".join(
    f"        ({literal(g)}, [{', '.join(literal(i) for i in ids)}])," for g, ids in catalog_groups
)
(root / "apple/Clue/Design/IconCatalog.swift").write_text(
    f"""// {catalog_header}
enum IconCatalog {{
    static let categories: [(name: String, icons: [String])] = [
{swift_catalog}
    ]

    static let all: [String] = {{
        var seen = Set<String>()
        return categories.flatMap(\\.icons).filter {{ seen.insert($0).inserted }}
    }}()
    static let allSet = Set(all)
}}
""",
    encoding="utf-8",
)


def drawable(name: str) -> str:
    # Same names as android-native/tools/svg2vd.py gives the drawables.
    import re
    special = {"#": "hash", "@": "at"}
    if name in special:
        n = special[name]
    else:
        n = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name).lower()
        n = n.replace("%", "pct").replace("-", "_")
        n = re.sub(r"[^a-z0-9_]", "_", n)
    return f"ic_item_{n}"


kotlin_catalog = "\n".join(
    f"        {kotlin(g)} to listOf({', '.join(kotlin(i) for i in ids)})," for g, ids in catalog_groups
)
kotlin_drawables = "\n".join(
    f"        {kotlin(i)} to R.drawable.{drawable(i)}," for _, ids in catalog_groups for i in ids
)
(root / "android-native/app/src/main/kotlin/com/forgottenthings/forgotten_things/ui/IconCatalog.kt").write_text(
    f"""// {catalog_header}
package com.forgottenthings.forgotten_things.ui

import com.forgottenthings.forgotten_things.R

object IconCatalog {{
    val categories: List<Pair<String, List<String>>> = listOf(
{kotlin_catalog}
    )

    val all: List<String> = categories.flatMap {{ it.second }}.distinct()
    val allSet: Set<String> = all.toSet()

    /** Drawable for each item icon name. */
    val drawables: Map<String, Int> by lazy {{ hashMapOf(
{kotlin_drawables}
    ) }}
}}
""",
    encoding="utf-8",
)

cases = json.loads((root / "docs/native-migration/icon-search-cases.json").read_text(encoding="utf-8"))
for query, icon in cases["searches"]:
    assert icon in entries, f"search case {query!r}: unknown icon {icon}"
    assert not entries[icon].get("hidden"), f"search case {query!r}: {icon} is hidden"
for title, content, icon in cases["suggestions"]:
    assert icon in entries, f"suggestion case {title!r}: unknown icon {icon}"
    assert not entries[icon].get("hidden"), f"suggestion case {title!r}: {icon} is hidden"
case_header = "Generated from docs/native-migration/icon-search-cases.json by generate_icon_tags.py. Do not edit."

swift_searches = "\n".join(f"        ({literal(q)}, {literal(i)})," for q, i in cases["searches"])
swift_suggestions = "\n".join(f"        ({literal(t)}, {literal(c)}, {literal(i)})," for t, c, i in cases["suggestions"])
(root / "apple/ClueKit/Tests/ClueKitTests/IconSearchCases.swift").write_text(
    f"""// {case_header}
enum IconSearchCases {{
    /// A search and the icon it should find among the first 5 results.
    static let searches: [(String, String)] = [
{swift_searches}
    ]

    /// A note's title and text, and an icon among its first 3 suggestions.
    static let suggestions: [(String, String, String)] = [
{swift_suggestions}
    ]
}}
""",
    encoding="utf-8",
)

kotlin_searches = "\n".join(f"        {kotlin(q)} to {kotlin(i)}," for q, i in cases["searches"])
kotlin_suggestions = "\n".join(f"        Triple({kotlin(t)}, {kotlin(c)}, {kotlin(i)})," for t, c, i in cases["suggestions"])
(root / "android-native/core/src/test/kotlin/com/forgottenthings/clue/core/IconSearchCases.kt").write_text(
    f"""// {case_header}
package com.forgottenthings.clue.core

object IconSearchCases {{
    /** A search and the icon it should find among the first 5 results. */
    val searches = listOf(
{kotlin_searches}
    )

    /** A note's title and text, and an icon among its first 3 suggestions. */
    val suggestions = listOf(
{kotlin_suggestions}
    )
}}
""",
    encoding="utf-8",
)

csharp_searches = "\n".join(f"        ({literal(q)}, {literal(i)})," for q, i in cases["searches"])
csharp_suggestions = "\n".join(f"        ({literal(t)}, {literal(c)}, {literal(i)})," for t, c, i in cases["suggestions"])
(root / "windows-native/Clue.Core.Tests/IconSearchCases.cs").write_text(
    f"""// {case_header}
namespace Clue.Core.Tests;

internal static class IconSearchCases
{{
    /// <summary>A search and the icon it should find among the first 5 results.</summary>
    public static readonly (string Query, string Icon)[] Searches =
    [
{csharp_searches}
    ];

    /// <summary>A note's title and text, and an icon among its first 3 suggestions.</summary>
    public static readonly (string Title, string Content, string Icon)[] Suggestions =
    [
{csharp_suggestions}
    ];
}}
""",
    encoding="utf-8",
)

print(f"Wrote {len(entries)} icons ({len(hidden)} hidden from the picker) in {len(groups)} groups, and {len(cases['searches'])} search cases.")
