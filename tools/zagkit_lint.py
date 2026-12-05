#!/usr/bin/env python3
"""tools/zagkit_lint.py: Z001-Z004 reference implementation (parity oracle; the
canonical lint is tools/zagkit_lint.zag, spec in docs/w7/API.md).

Usage: python3 tools/zagkit_lint.py <app.zag>... [--max N]

App code must not choose sizes, gaps or colours: those come from tokens and
components. This rejects, with a fix in every message:
  Z001  float literal (a coordinate, size, alpha) other than 0.0 / 1.0 / 0.5
        (struct field initializers such as `.level = 0.62` are data and allowed)
  Z002  token parameter given a number: vstack/hstack/zstack/pad_xy/fixed/
        align/justify/gap args must be Space./Dim./Align./Justify. tokens
        (znc does not type-check enum call arguments yet)
  Z003  raw colour: srgb( / m.v3( / 0xRRGGBB in app code; use a colour role
  Z004  pixel-placement call in app code (draw.*, text.draw*, icons.draw):
        use a component inside a stack
Exit status 1 if anything is found. Toolkit internals (render/, ui/, kit/,
gfx/, core/) are not app code and are not linted.
"""
import re
import sys

TOKEN_FNS = {
    "vstack": ["Space", "Space"], "hstack": ["Space", "Space"], "zstack": ["Space"],
    "pad_xy": ["Space", "Space"], "fixed": ["Dim", "Dim"],
    "align": ["Align"], "justify": ["Justify"], "gap": ["Space"],
}
ALLOWED_FLOATS = {"0.0", "1.0", "0.5"}


def strip(line):
    out, q = [], False
    i = 0
    while i < len(line):
        c = line[i]
        if not q and line.startswith("//", i):
            break
        if c == '"':
            q = not q
            out.append('"')
        elif q:
            out.append(" ")
        else:
            out.append(c)
        i += 1
    return "".join(out)


def split_args(s):
    depth, cur, args = 0, "", []
    for c in s:
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                break
            depth -= 1
        if c == "," and depth == 0:
            args.append(cur.strip())
            cur = ""
        else:
            cur += c
    args.append(cur.strip())
    return args


def lint(path):
    found = []
    for n, raw in enumerate(open(path, encoding="utf-8"), 1):
        line = strip(raw)
        if not line.strip() or line.lstrip().startswith("@import"):
            continue
        for m in re.finditer(r"(?<![\w.])(\d+\.\d+)(?![\w.])", line):
            # A field initializer (`.brightness = 0.62`) is app data (a model
            # value), not a layout number: zk takes no numeric layout argument.
            if re.search(r"\.\w+\s*=\s*-?\s*$", line[:m.start()]):
                continue
            if m.group(1) not in ALLOWED_FLOATS:
                found.append((n, m.start() + 1, "Z001", f"raw number {m.group(1)}: use a Space./Dim. token, "
                              "a type role, or let the component size itself"))
        for m in re.finditer(r"(?<!fn )(?:\b\w+\.)?\b(" + "|".join(TOKEN_FNS) + r")\(", line):
            args = split_args(line[m.end():])
            kinds = TOKEN_FNS[m.group(1)]
            for k, a in enumerate(args[1:1 + len(kinds)]):
                if a and not re.search(r"\b" + kinds[k] + r"\.\w+$", a):
                    found.append((n, m.start() + 1, "Z002", f"{m.group(1)}() argument {k + 2} is `{a}`: "
                                  f"pass a {kinds[k]}.<token> (e.g. {kinds[k]}."
                                  f"{ {'Space': 'sp4', 'Dim': 'd44', 'Align': 'center', 'Justify': 'between'}[kinds[k]] })"))
        if re.search(r"(?<!fn )\bsrgb\(|\bm\.v3\(|\b0x[0-9A-Fa-f]{6}\b", line):
            found.append((n, 1, "Z003", "raw colour: use a colour role (Role.accent, Role.text, ...)"))
        if re.search(r"\b(draw\.\w+|text\.draw\w*|icons\.draw)\(", line):
            found.append((n, 1, "Z004", "pixel placement in app code: use a component "
                          "(text(), icon(), card() ...) inside a stack"))
    # `// lint:allow Z00x` on a line suppresses that code there
    raw_lines = open(path, encoding="utf-8").read().split("\n")
    return [f for f in found
            if not ("lint:allow" in raw_lines[f[0] - 1] and f[2] in raw_lines[f[0] - 1])]


def main():
    paths = [a for a in sys.argv[1:] if not a.startswith("--")]
    total = 0
    by_code = {}
    for p in paths:
        for n, col, code, msg in lint(p):
            total += 1
            by_code[code] = by_code.get(code, 0) + 1
            print(f"{p}:{n}:{col} {code} {msg}")
    summary = ", ".join(f"{k}={v}" for k, v in sorted(by_code.items())) or "clean"
    print(f"zagkit_lint: {total} finding(s) ({summary})")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
