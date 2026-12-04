#!/usr/bin/env python3
"""Turns icon-tags.json into the icon search data for both apps.

icon-tags.json is the one place to edit icon names and tags. Run this from
the repository root after changing it:

    python3 docs/native-migration/generate_icon_tags.py

It writes apple/ClueKit/Sources/ClueKit/IconTags.swift and
android-native/core/src/main/kotlin/com/forgottenthings/clue/core/IconTags.kt.
"""
import json
import pathlib

root = pathlib.Path(__file__).resolve().parents[2]
source = root / "docs/native-migration/icon-tags.json"
entries = json.loads(source.read_text(encoding="utf-8"))

for icon, entry in entries.items():
    assert entry["name"].strip(), f"{icon}: empty name"
    assert entry["tags"], f"{icon}: no tags"


def literal(text: str) -> str:
    # JSON string escaping is valid in both Swift and Kotlin for these strings,
    # apart from `$`, which Kotlin would read as a template.
    return json.dumps(text, ensure_ascii=False)


header = "Generated from docs/native-migration/icon-tags.json by generate_icon_tags.py. Do not edit."

swift_rows = "\n".join(
    f"        IconEntry(id: {literal(icon)}, name: {literal(e['name'])}, tags: [{', '.join(literal(t) for t in e['tags'])}]),"
    for icon, e in entries.items()
)
(root / "apple/ClueKit/Sources/ClueKit/IconTags.swift").write_text(
    f"""// {header}
/// Every icon's readable name and search tags, in the icon catalog's order.
public enum IconTags {{
    public static let entries: [IconEntry] = [
{swift_rows}
    ]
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
        f"        IconEntry({kotlin(icon)}, {kotlin(e['name'])}, listOf({', '.join(kotlin(t) for t in e['tags'])})),"
        for icon, e in chunk
    )
    + "\n    )"
    for n, chunk in enumerate(chunks)
)
kotlin_join = " + ".join(f"part{n}()" for n in range(len(chunks)))
(root / "android-native/core/src/main/kotlin/com/forgottenthings/clue/core/IconTags.kt").write_text(
    f"""// {header}
package com.forgottenthings.clue.core

/** Every icon's readable name and search tags, in the icon catalog's order. */
object IconTags {{
    val entries: List<IconEntry> by lazy {{ {kotlin_join} }}

{kotlin_parts}
}}
""",
    encoding="utf-8",
)

print(f"Wrote {len(entries)} icons.")
