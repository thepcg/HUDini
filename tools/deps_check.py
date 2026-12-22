"""Check 7 of the gate: a file asks only its own layer or a lower one.

The addon's folders are layers, in the order of LAYERS. A file may use
"ns.Name" when Name is made in its own layer or in one before it. A lower
layer that must react to a higher one offers a hook (Core/Hooks.lua) and the
higher one adds itself. So the HUD never knows a feature by name, and a
feature can go without a change below it.

The reader is a plain text search: "ns.Name" with comments and strings left
out. A name is made where it is assigned (ns.Name = ..., function ns.Name).
A name nobody makes is a break too: a typing mistake, or a rename that
missed a caller. Members of the shared tables (Bars.X, Alerts.X, Auras.X,
Panel.X, HUDini:X) are not read.

Run it alone:  python tools/deps_check.py          the breaks
               python tools/deps_check.py --graph  who uses whom, by folder
"""

import collections
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# Lowest first. The folders on one line are one layer.
LAYERS = [
    ("Core", "Locales"),
    ("Spells", "Classes", "Sound"),
    ("Look",),
    ("HUD", "Blizzard"),
    ("Bars",),
    ("Auras",),
    ("Alerts", "Timers"),
    ("Feed", "Extras"),
    ("Pages", "Options", "Debug"),
]
RANK = {name: i for i, layer in enumerate(LAYERS) for name in layer}

# file -> names it may use from a higher layer, each with its reason.
ALLOWED = {}

STRIP = re.compile(r"--\[(=*)\[.*?\]\1\]|--[^\n]*|\"(?:\\.|[^\"\\\n])*\"|'(?:\\.|[^'\\\n])*'", re.S)
MAKES = re.compile(r"(?:function\s+ns\.(\w+)\s*\()|(?:\bns\.(\w+)(?:\s*,\s*ns\.\w+)*\s*=(?!=))")
USES = re.compile(r"\bns\.(\w+)")


def blank(source):
    """The source with comments and strings as spaces, lines kept."""
    return STRIP.sub(lambda m: re.sub(r"[^\n]", " ", m[0]), source)


def read(files):
    """files: {path: source}. Returns {name: {path}} made, {path: {name: line}} used."""
    made, used = collections.defaultdict(set), {}
    for path, source in files.items():
        text = blank(source)
        for m in MAKES.finditer(text):
            for name in USES.findall(m[0]) or [m[1]]:
                made[name].add(path)
        used[path] = {}
        for m in USES.finditer(text):
            used[path].setdefault(m[1], text.count("\n", 0, m.start()) + 1)
    return made, used


def scan(files, allowed=None):
    """The breaks: ["file:line uses ns.X, made in ..."]."""
    allowed = ALLOWED if allowed is None else allowed
    made, used = read(files)
    out = []
    for path, names in used.items():
        rank = RANK.get(path.split("/")[0])
        if rank is None:
            out.append("%s: its folder is not in LAYERS (tools/deps_check.py)" % path)
            continue
        for name, line in names.items():
            homes = made.get(name)
            if name in allowed.get(path, ()):
                continue
            if not homes:
                out.append("%s:%d uses ns.%s, and no file makes it" % (path, line, name))
                continue
            low = min(RANK.get(h.split("/")[0], 99) for h in homes)
            if low > rank:
                out.append("%s:%d uses ns.%s, made in %s" % (path, line, name, ", ".join(sorted(homes))))
    return out


def self_test():
    files = {
        "Core/A.lua": "function ns.Low() end\n-- ns.High in a comment\nlocal s = 'ns.High'\n",
        "HUD/B.lua": "ns.Low()\nif ns.High then ns.High() end\n",
        "Options/C.lua": "function ns.High() end ns.One, ns.Two = 1, 2\nns.Low()",
    }
    got = scan(files, {})
    if got != ["HUD/B.lua:2 uses ns.High, made in Options/C.lua"]:
        return ["deps_check self test: %r" % (got,)]
    if scan(files, {"HUD/B.lua": {"High"}}) or "Two" not in read(files)[0]:
        return ["deps_check self test: allowed or a second name"]
    if scan({"HUD/B.lua": "\nns.Typo()"}, {}) != ["HUD/B.lua:2 uses ns.Typo, and no file makes it"]:
        return ["deps_check self test: a name nobody makes"]
    return []


def addon_files(root=ROOT):
    toc = (root / "HUDini.toc").read_text(encoding="utf-8")
    names = [l.strip().replace("\\", "/") for l in toc.splitlines()]
    return {n: (root / n).read_text(encoding="utf-8") for n in names
            if n.endswith(".lua") and not n.startswith("#") and (root / n).is_file()}


def check(root=ROOT):
    return self_test() + scan(addon_files(root))


def graph(files):
    made, used = read(files)
    edges = collections.Counter()
    for path, names in used.items():
        for name in names:
            for home in made.get(name, ()):
                a, b = path.split("/")[0], home.split("/")[0]
                if a != b and path not in made[name]:
                    edges[a, b] += 1
    for (a, b), n in sorted(edges.items()):
        print("%-9s -> %-9s %3d%s" % (a, b, n, "  UP" if RANK[b] > RANK[a] else ""))


if __name__ == "__main__":
    if "--graph" in sys.argv:
        graph(addon_files())
    else:
        found = check()
        print("\n".join(found) or "no breaks")
        sys.exit(1 if found else 0)
