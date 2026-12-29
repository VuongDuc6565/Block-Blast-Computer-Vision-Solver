"""Builds GridPuzzle.rbxlx from src/ so the game can be opened in Roblox Studio
without Rojo. Mirrors the layout in default.project.json.

    python3 tools/build_place.py
"""

from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUT = ROOT / "GridPuzzle.rbxlx"

_ref = 0


def ref() -> str:
    global _ref
    _ref += 1
    return f"RBX{_ref:08X}"


def item(cls: str, name: str, children: str = "", source: str | None = None) -> str:
    props = f'<string name="Name">{escape(name)}</string>'
    if source is not None:
        if "]]>" in source:
            raise ValueError(f"{name}: source contains ']]>'")
        props += f'<ProtectedString name="Source"><![CDATA[{source}]]></ProtectedString>'
    return f'<Item class="{cls}" referent="{ref()}"><Properties>{props}</Properties>{children}</Item>\n'


def scripts_in(folder: Path) -> str:
    out = ""
    for f in sorted(folder.glob("*.luau")):
        name = f.name
        if name.endswith(".server.luau"):
            cls, base = "Script", name[: -len(".server.luau")]
        elif name.endswith(".client.luau"):
            cls, base = "LocalScript", name[: -len(".client.luau")]
        else:
            cls, base = "ModuleScript", name[: -len(".luau")]
        out += item(cls, base, source=f.read_text(encoding="utf-8"))
    return out


def main() -> None:
    body = ""
    body += item("ReplicatedStorage", "ReplicatedStorage", item("Folder", "Shared", scripts_in(SRC / "shared")))
    body += item("ServerScriptService", "ServerScriptService", item("Folder", "Server", scripts_in(SRC / "server")))
    body += item(
        "StarterPlayer",
        "StarterPlayer",
        item("StarterPlayerScripts", "StarterPlayerScripts", item("Folder", "Client", scripts_in(SRC / "client"))),
    )
    xml = (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
        f"{body}</roblox>\n"
    )
    OUT.write_text(xml, encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
