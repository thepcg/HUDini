"""HUDini check gate. Run it through tools/check.ps1.

Checks, in order:
1. Every .lua file parses as Lua 5.1 (the WoW client's Lua).
2. Every file the .toc lists exists, and every .lua file is listed in the .toc.
3. Every test in tools/tests/test_*.lua passes (see tools/tests/harness.lua).
4. luacheck finds no warning in any .lua file (options: tools/luacheck_wow.lua).
   Mostly it finds a misspelled or unknown global, and an unused local.
5. No "Do not use" word of framework/glossary.md in player text: the Lua
   strings and the player docs (rules and allow-list: tools/glossary_check.py).
6. No player text in a Lua string outside Locales/enUS.lua, and every key
   the code asks for has a text there (rules: tools/locale_check.py).
7. A file uses only its own layer or a lower one (tools/deps_check.py).

Prints "all passed" and exits 0 only when every check passes.
Judge a run by the "all passed" line, not only by the exit code.
"""
import concurrent.futures
import importlib.util
import os
import pathlib
import sys

import lupa.lua51 as lua51

ROOT = pathlib.Path(__file__).resolve().parent.parent
SKIP = {"tools", "docs", "tickets", "decisions", "framework"}  # and every folder that starts with "."

TESTS = ROOT / "tools" / "tests"
LUACHECK = ROOT.parent / ".tools" / "luacheck" / "src"
LINT_SETUP = r"""function(cfg, cfgname, src)
	package.path = src .. "/?.lua;" .. src .. "/?/init.lua"
	package.cpath = ""
	local f, e = loadstring(cfg, cfgname)
	if not f then return nil, e end
	local ok, opts = pcall(f)
	if not ok or type(opts) ~= "table" then return nil, cfgname:sub(2) .. " did not return a table: " .. tostring(opts) end
	local okL, luacheck = pcall(require, "luacheck")
	if not okL then return nil, tostring(luacheck) end
	if luacheck._VERSION ~= "1.2.0" then
		return nil, "found luacheck " .. tostring(luacheck._VERSION) .. ", the gate needs 1.2.0"
	end
	-- files = { ["Core.lua"] = { ignore = {...} } }: more ignores for one file.
	local files = opts.files or {}
	opts.files = nil
	local names = {}
	for name in pairs(files) do names[#names + 1] = name end
	local function lint(rel, text)
		local o = {}
		for k, v in pairs(opts) do o[k] = v end
		if files[rel] then
			o.ignore = {}
			for _, x in ipairs(opts.ignore or {}) do o.ignore[#o.ignore + 1] = x end
			for _, x in ipairs(files[rel].ignore or {}) do o.ignore[#o.ignore + 1] = x end
		end
		local okC, report = pcall(luacheck.check_strings, { text }, o)
		if not okC then return rel .. ": luacheck stopped: " .. tostring(report) end
		local r = report[1]
		if r.fatal then return rel .. ": luacheck could not check it (" .. tostring(r.fatal) .. ")" end
		local out = {}
		for _, ev in ipairs(r) do
			out[#out + 1] = ("%s:%d:%d: (W%s) %s"):format(rel, ev.line, ev.column, ev.code, luacheck.get_message(ev))
		end
		return table.concat(out, "\n")
	end
	return lint, table.concat(names, "\n")
end"""

RUN = (
    "function(h, hn, s, sn)"
    " local f, e = loadstring(h, hn) if not f then return e end"
    " local ok, err = pcall(f) if not ok then return tostring(err) end"
    " f, e = loadstring(s, sn) if not f then return e end"
    " ok, err = pcall(f) if not ok then return tostring(err) end"
    " end"
)


def run_test_file(name):
    """One test file in a fresh Lua 5.1 state. Returns (test count, failures)."""
    state = lua51.LuaRuntime()
    state.globals().H_ROOT = ROOT.as_posix()
    err = state.eval(RUN)(
        (TESTS / "harness.lua").read_text(encoding="utf-8"), "@tools/tests/harness.lua",
        (TESTS / name).read_text(encoding="utf-8"), "@tools/tests/" + name,
    )
    if err:
        return 0, ["test: %s did not run: %s" % (name, err)]
    results = state.globals().H.results
    if len(results) == 0:
        return 0, ["test: %s has no tests" % name]
    out = []
    for i in range(1, len(results) + 1):
        r = results[i]
        if not r.ok:
            out.append("test: %s: %s: %s" % (name, r.name, r.err))
    return len(results), out


def lint_file(rel):
    """luacheck on one addon file. Returns (warning count, failures, the files
    luacheck_wow.lua names)."""
    state = lua51.LuaRuntime()
    cfg = ROOT / "tools" / "luacheck_wow.lua"
    lint, info = state.eval(LINT_SETUP)(
        cfg.read_text(encoding="utf-8"), "@tools/luacheck_wow.lua", LUACHECK.as_posix())
    if lint is None:
        return 0, ["luacheck: " + str(info)], []
    text = (ROOT / rel).read_text(encoding="utf-8")
    lines = [x for x in str(lint(rel, text)).split("\n") if x]
    return len(lines), ["luacheck: " + x for x in lines], [x for x in str(info).split("\n") if x]


def main():
    failures = []
    lua = lua51.LuaRuntime()
    parse = lua.eval("function(s, n) local f, e = loadstring(s, n) return e end")

    lua_files = sorted(
        p for p in ROOT.rglob("*.lua")
        if not SKIP.intersection(p.relative_to(ROOT).parts)
        and not any(x.startswith(".") for x in p.relative_to(ROOT).parts)
    )
    for p in lua_files:
        rel = p.relative_to(ROOT).as_posix()
        err = parse(p.read_text(encoding="utf-8"), "@" + rel)
        if err:
            failures.append("syntax: " + str(err))

    tocs = sorted(ROOT.glob("*.toc"))
    if not tocs:
        failures.append("toc: no .toc file in " + str(ROOT))
    listed = set()
    for toc in tocs:
        for line in toc.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            rel = line.replace("\\", "/")
            listed.add(rel)
            if not (ROOT / rel).is_file():
                failures.append("toc: %s lists %s, which does not exist" % (toc.name, rel))
    for p in lua_files:
        rel = p.relative_to(ROOT).as_posix()
        if rel not in listed:
            failures.append("toc: %s is not listed in any .toc" % rel)


    # Checks 3 and 4 are the slow ones. Each file is on its own, so they run
    # side by side; the biggest files go first, so no long one runs last alone.
    test_files = sorted(TESTS.glob("test_*.lua"))
    if not test_files:
        failures.append("test: no tools/tests/test_*.lua file found")
    has_luacheck = (LUACHECK / "luacheck" / "init.lua").is_file()
    if not has_luacheck:
        failures.append("luacheck: %s is missing; see tools/check.ps1" % LUACHECK)
    test_count = lint_warnings = 0
    named = set()
    workers = max(1, min(12, (os.cpu_count() or 2) // 2))
    with concurrent.futures.ProcessPoolExecutor(workers) as pool:
        jobs = [(p.stat().st_size, run_test_file, p.name) for p in test_files]
        if has_luacheck:
            jobs += [(p.stat().st_size, lint_file, p.relative_to(ROOT).as_posix()) for p in lua_files]
        jobs.sort(key=lambda j: -j[0])
        done = [(fn, pool.submit(fn, arg)) for _, fn, arg in jobs]
        for fn, job in done:
            result = job.result()
            if fn is run_test_file:
                test_count += result[0]
            else:
                lint_warnings += result[0]
                named.update(result[2])
            failures += sorted(result[1])
    rels = {p.relative_to(ROOT).as_posix() for p in lua_files}
    for name in sorted(named - rels):
        failures.append("luacheck: tools/luacheck_wow.lua has ignores for %s, "
                        "which is not an addon .lua file" % name)

    # Check 5: the glossary. -I keeps tools/ off sys.path, so load it by path.
    spec = importlib.util.spec_from_file_location("glossary_check", ROOT / "tools" / "glossary_check.py")
    glossary = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(glossary)
    glossary_failures, glossary_words, glossary_review = glossary.run(ROOT)
    failures += glossary_failures

    # Check 6: the locale. It reads the Lua strings with the glossary's reader.
    spec = importlib.util.spec_from_file_location("locale_check", ROOT / "tools" / "locale_check.py")
    locale = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(locale)
    locale_failures, locale_keys = locale.run(ROOT, glossary, lua51)
    failures += locale_failures

    # Check 7: the layers.
    spec = importlib.util.spec_from_file_location("deps_check", ROOT / "tools" / "deps_check.py")
    deps = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(deps)
    deps_failures = deps.check(ROOT)
    failures += ["layers: " + f for f in deps_failures]

    print("checked %d Lua files and %d toc file(s)" % (len(lua_files), len(tocs)))
    print("ran %d test(s) in %d file(s)" % (test_count, len(test_files)))
    print("luacheck: %d warning(s)" % lint_warnings)
    print("glossary: %d banned word(s) scanned, %d hit(s); left to review: %s"
          % (len(glossary_words), len(glossary_failures), ", ".join(glossary_review)))
    print("locale: %d key(s) asked for, %d hit(s)" % (locale_keys, len(locale_failures)))
    print("layers: %d break(s)" % len(deps_failures))
    if failures:
        for f in failures:
            print("FAIL " + f)
        print("%d check(s) failed" % len(failures))
        sys.exit(1)
    print("all passed")


if __name__ == "__main__":
    main()
