#!/usr/bin/env python3
"""Pack the Luau sources in this repo into a standalone Roblox place file.

Roblox's XML place format (.rbxlx) is a tree of <Item class="..."> nodes. We only
need a handful of services and scripts, because the entire world, karts and UI are
constructed at runtime by SmashKarts.server.luau / SmashKartsClient.client.luau.

Usage:
    python tools/build_place.py                # writes ./SmashKarts.rbxlx
    python tools/build_place.py -o Foo.rbxlx   # custom output

No third-party dependencies.
"""

from __future__ import annotations

import argparse
import pathlib
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parents[1]

# (instance name, class name, source path)
REPLICATED = [
    ("GameConfig", "ModuleScript", "src/ReplicatedStorage/GameConfig.luau"),
    ("KartFactory", "ModuleScript", "src/ReplicatedStorage/KartFactory.luau"),
]
SERVER = [
    ("SmashKarts", "Script", "src/ServerScriptService/SmashKarts.server.luau"),
    ("ArenaBuilder", "ModuleScript", "src/ServerScriptService/ArenaBuilder.luau"),
    ("BotAI", "ModuleScript", "src/ServerScriptService/BotAI.luau"),
]
CLIENT = [
    (
        "SmashKartsClient",
        "LocalScript",
        "src/StarterPlayer/StarterPlayerScripts/SmashKartsClient.client.luau",
    ),
]


def xml_escape(text: str) -> str:
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def cdata(text: str) -> str:
    """CDATA wrapper that stays valid even if the source contains ']]>'."""
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"


class Builder:
    def __init__(self) -> None:
        self.next_ref = 0
        self.lines: list[str] = []

    def _ref(self) -> str:
        self.next_ref += 1
        return f"RBX{self.next_ref}"

    def open_item(self, cls: str, name: str, source: str | None = None) -> None:
        self.lines.append(f'\t<Item class="{cls}" referent="{self._ref()}">')
        self.lines.append("\t\t<Properties>")
        self.lines.append(f'\t\t\t<string name="Name">{xml_escape(name)}</string>')
        if source is not None:
            self.lines.append('\t\t\t<ProtectedString name="Source">' + cdata(source) + "</ProtectedString>")
        self.lines.append("\t\t</Properties>")

    def close_item(self) -> None:
        self.lines.append("\t</Item>")

    def add_script(self, cls: str, name: str, source: str) -> None:
        self.open_item(cls, name, source)
        self.close_item()


def main() -> int:
    parser = argparse.ArgumentParser(description="Build SmashKarts.rbxlx")
    parser.add_argument("-o", "--output", default=str(ROOT / "SmashKarts.rbxlx"))
    args = parser.parse_args()

    missing = [
        path for _, _, path in REPLICATED + SERVER + CLIENT if not (ROOT / path).is_file()
    ]
    if missing:
        print("Missing source files:", file=sys.stderr)
        for path in missing:
            print("  " + path, file=sys.stderr)
        return 1

    b = Builder()
    # No XML declaration: Roblox place files start directly with <roblox>, and
    # tooling (Lune, Roblox's own detector) recognises the format by that prefix.
    b.lines.append(
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
    )
    b.lines.append("\t<External>null</External>")
    b.lines.append("\t<External>nil</External>")

    # Workspace is where the server builds the arena and spawns karts.
    b.open_item("Workspace", "Workspace")
    b.close_item()

    b.open_item("ReplicatedStorage", "ReplicatedStorage")
    for name, cls, rel in REPLICATED:
        b.add_script(cls, name, (ROOT / rel).read_text(encoding="utf-8"))
    b.close_item()

    b.open_item("ServerScriptService", "ServerScriptService")
    for name, cls, rel in SERVER:
        b.add_script(cls, name, (ROOT / rel).read_text(encoding="utf-8"))
    b.close_item()

    b.open_item("StarterPlayer", "StarterPlayer")
    b.open_item("StarterPlayerScripts", "StarterPlayerScripts")
    for name, cls, rel in CLIENT:
        b.add_script(cls, name, (ROOT / rel).read_text(encoding="utf-8"))
    b.close_item()
    b.close_item()

    b.lines.append("</roblox>")
    out = "\n".join(b.lines) + "\n"

    # Validate the XML we are about to write, so a broken place never ships.
    try:
        parsed = ET.fromstring(out)
    except ET.ParseError as exc:
        print(f"internal error: generated XML is invalid: {exc}", file=sys.stderr)
        return 2
    assert parsed.tag == "roblox"

    output = pathlib.Path(args.output)
    output.write_text(out, encoding="utf-8")
    print(f"wrote {output} ({output.stat().st_size:,} bytes)")
    for name, cls, rel in REPLICATED + SERVER + CLIENT:
        size = (ROOT / rel).stat().st_size
        print(f"  {cls:<12} {name:<18} {size:>7,} bytes  <- {rel}")
    print(f"  XML OK: {len(parsed.findall('.//Item'))} instances")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
