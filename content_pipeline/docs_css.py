"""
The guides' own stylesheet, applied to their pages the way a browser does.

The app draws a guide as its page looks: every element with the style its
stylesheet gives it. A browser works that out when it shows the page; the
app gets it worked out here, once: each rule matched against the page
(soupsieve), the winner of every property found by importance, specificity
and order, inherited properties passed down, var() followed, em, ch and
vw turned into pixels, the shorthands spelled out.

Two things a stylesheet leaves open are kept open:
  - the colours: a colour of the guide's own palette stays a name ($ink-2,
    $c-simple, mix($c-simple 45% $line)), which the app looks up in the
    theme's shade - light or dark;
  - the width: rules under @media (min-width) apply only on a wide enough
    screen, so the style is worked out for every width at which one of them
    starts or stops, and the app takes the one for its width.
"""
import re

from bs4 import Tag

# What a browser gives an element before any stylesheet (the bits these
# pages rely on). The guides have no doctype, so a browser shows them in
# quirks mode, where a table does not inherit its page's font size, weight,
# style and line height but starts over from the defaults (Firefox's and
# Chrome's quirks sheets alike).
UA = """
html,body,div,section,article,header,footer,main,nav,figure,figcaption,
p,h1,h2,h3,h4,h5,h6,ul,ol,blockquote,form,address{display:block}
li{display:list-item}
table{display:table;border-collapse:separate}
table{line-height:normal;font-size:16px;font-weight:400;font-style:normal;
font-variant-numeric:normal;text-align:start;white-space:normal}
thead,tbody,tfoot{display:table-row-group}
tr{display:table-row}
td,th{display:table-cell;padding:1px;vertical-align:middle}
th{font-weight:700;text-align:center}
h1{font-size:2em;font-weight:700;margin:.67em 0}
h2{font-size:1.5em;font-weight:700;margin:.83em 0}
h3{font-size:1.17em;font-weight:700;margin:1em 0}
h4{font-size:1em;font-weight:700;margin:1.33em 0}
p{margin:1em 0}
ul,ol{margin:1em 0;padding-left:40px}
ul{list-style:disc}
ol{list-style:decimal}
li ul,li ol{margin:0}
b,strong{font-weight:700}
i,em{font-style:italic}
u{text-decoration:underline}
a{text-decoration:underline}
figure{margin:1em 40px}
code{font-family:monospace}
svg{display:inline}
"""

INHERITED = {
    "color", "font-family", "font-size", "font-weight", "font-style",
    "line-height", "letter-spacing", "text-transform", "text-align",
    "white-space", "list-style", "font-variant-numeric", "visibility",
}

# what the app draws with; anything else is left out
KEEP = INHERITED | {
    "display", "position", "top", "left", "right", "bottom",
    "width", "height", "min-width", "max-width", "max-height",
    "margin-top", "margin-right", "margin-bottom", "margin-left",
    "padding-top", "padding-right", "padding-bottom", "padding-left",
    "border-top-width", "border-right-width", "border-bottom-width",
    "border-left-width", "border-top-color", "border-right-color",
    "border-bottom-color", "border-left-color", "border-top-style",
    "border-right-style", "border-bottom-style", "border-left-style",
    "border-radius", "background-color", "box-shadow", "opacity",
    "overflow-x", "overflow-y", "gap", "row-gap", "column-gap",
    "grid-template-columns", "flex-direction", "flex-wrap", "align-items",
    "justify-content", "align-self", "flex", "text-decoration",
    "text-decoration-color", "text-decoration-thickness", "vertical-align",
    "border-collapse", "content",
}

DEFAULTS = {
    "display": "inline", "position": "static", "opacity": "1",
    "overflow-x": "visible", "overflow-y": "visible", "flex-direction": "row",
    "flex-wrap": "nowrap", "align-items": "normal", "justify-content": "normal",
    "align-self": "auto", "vertical-align": "baseline", "flex": "0 1 auto",
    "border-collapse": "separate", "background-color": "transparent",
    "box-shadow": "none", "text-decoration": "none",
}
for side in ("top", "right", "bottom", "left"):
    DEFAULTS[f"margin-{side}"] = "0"
    DEFAULTS[f"padding-{side}"] = "0"
    DEFAULTS[f"border-{side}-width"] = "0"
    DEFAULTS[f"border-{side}-style"] = "none"
    DEFAULTS[f"border-{side}-color"] = "currentColor"

ROOT_DEFAULTS = {
    "color": "#000000", "font-family": "sans-serif", "font-size": "16",
    "font-weight": "400", "font-style": "normal", "line-height": "normal",
    "letter-spacing": "0", "text-transform": "none", "text-align": "start",
    "white-space": "normal", "list-style": "disc",
    "font-variant-numeric": "normal", "visibility": "visible",
}

SIDES = ("top", "right", "bottom", "left")


def split_top(value, sep=","):
    """Split at separators outside brackets."""
    out, depth, cur = [], 0, ""
    for ch in value:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == sep and depth == 0:
            out.append(cur)
            cur = ""
        else:
            cur += ch
    out.append(cur)
    return [x.strip() for x in out]


def boxes(value):
    """1-4 values of a box shorthand, spelled out for the four sides."""
    v = split_top(value, " ")
    v = [x for x in v if x]
    if len(v) == 1:
        v = v * 4
    elif len(v) == 2:
        v = [v[0], v[1], v[0], v[1]]
    elif len(v) == 3:
        v = [v[0], v[1], v[2], v[1]]
    return v[:4]


STYLES = {"none", "solid", "dashed", "dotted", "double", "hidden"}


def border_parts(value):
    width, style, color = None, None, None
    for tok in split_top(value, " "):
        if not tok:
            continue
        if tok in STYLES:
            style = tok
        elif re.match(r"^-?[\d.]+(px|em)?$", tok) or tok in (
                "thin", "medium", "thick"):
            width = {"thin": "1px", "medium": "3px", "thick": "5px"}.get(
                tok, tok)
        else:
            color = tok
    return width, style, color


def expand(prop, value):
    """A declaration, its shorthand spelled out into what the app draws."""
    if prop in ("margin", "padding"):
        return [(f"{prop}-{s}", v) for s, v in zip(SIDES, boxes(value))]
    if prop == "border" or prop in (f"border-{s}" for s in SIDES):
        sides = SIDES if prop == "border" else (prop.split("-")[1],)
        w, st, c = border_parts(value)
        out = []
        for s in sides:
            out += [(f"border-{s}-width", w or ("3px" if st else "0")),
                    (f"border-{s}-style", st or "none"),
                    (f"border-{s}-color", c or "currentColor")]
        return out
    if prop in ("border-width", "border-style", "border-color"):
        kind = prop.split("-")[1]
        return [(f"border-{s}-{kind}", v) for s, v in zip(SIDES,
                                                            boxes(value))]
    if prop == "background":
        # only a colour is drawn here
        for tok in split_top(value, " "):
            if tok.startswith(("#", "rgb", "var(", "color-mix", "$")) or \
                    tok in ("transparent", "white", "black", "none"):
                return [("background-color",
                         "transparent" if tok == "none" else tok)]
        return []
    if prop == "overflow":
        v = split_top(value, " ")
        return [("overflow-x", v[0]), ("overflow-y", v[-1])]
    if prop == "gap":
        v = split_top(value, " ")
        return [("row-gap", v[0]), ("column-gap", v[-1])]
    if prop == "inset":
        return [(s, v) for s, v in zip(SIDES, boxes(value))]
    if prop == "list-style":
        return [("list-style", "none" if "none" in value else value)]
    if prop == "text-decoration":
        parts = split_top(value, " ")
        out = [("text-decoration", "underline" if "underline" in parts else
                "line-through" if "line-through" in parts else "none")]
        for p in parts:
            if p not in ("underline", "line-through", "none", "solid",
                         "dotted", "wavy", "dashed") and not re.match(
                             r"^[\d.]+(px|em)$", p):
                out.append(("text-decoration-color", p))
            elif re.match(r"^[\d.]+(px|em)$", p):
                out.append(("text-decoration-thickness", p))
        return out
    return [(prop, value)]


def parse_css(css):
    """The stylesheet's rules: (selector, [(prop, value, important)], media)
    where media is None, ("min", px) or ("max", px); the dark palette, the
    theme switch and motion settings are not rules for this."""
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    rules = []
    i = 0

    def block(text, media):
        for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", text):
            sel = m[1].strip()
            if not sel or sel.startswith("@"):
                continue
            decls = []
            for d in split_top(m[2], ";"):
                if ":" not in d:
                    continue
                k, v = d.split(":", 1)
                k, v = k.strip().lower(), v.strip()
                imp = v.endswith("!important")
                v = v.replace("!important", "").strip()
                decls.append((k, v, imp))
            rules.append((sel, decls, media))

    while i < len(css):
        at = css.find("@media", i)
        if at < 0:
            block(css[i:], None)
            break
        block(css[i:at], None)
        brace = css.find("{", at)
        cond = css[at + 6:brace].strip()
        depth, j = 1, brace + 1
        while depth and j < len(css):
            depth += {"{": 1, "}": -1}.get(css[j], 0)
            j += 1
        inner = css[brace + 1:j - 1]
        m = re.search(r"\((min|max)-width\s*:\s*(\d+)px\)", cond)
        if m and "prefers" not in cond:
            block(inner, (m[1], int(m[2])))
        i = j
    return rules


def specificity(sel):
    """(ids, classes and the like, types) of one selector."""
    s = re.sub(r'"[^"]*"|\'[^\']*\'', "", sel)
    a = b = c = 0
    for inner in re.findall(r":not\(([^)]*)\)", s):
        ia, ib, ic = specificity(inner)
        a, b, c = a + ia, b + ib, c + ic
    s = re.sub(r":not\([^)]*\)", "", s)
    b += len(re.findall(r"\[[^\]]*\]", s))
    s = re.sub(r"\[[^\]]*\]", "", s)
    c += len(re.findall(r"::[\w-]+", s))
    s = re.sub(r"::[\w-]+", "", s)
    a += len(re.findall(r"#[\w-]+", s))
    b += len(re.findall(r"\.[\w-]+", s))
    b += len(re.findall(r":[\w-]+(?:\([^)]*\))?", s))
    s = re.sub(r":[\w-]+(?:\([^)]*\))?|#[\w-]+|\.[\w-]+", "", s)
    c += len(re.findall(r"(?:^|[\s>+~])([a-zA-Z][\w-]*)", s))
    return (a, b, c)


INTERACTIVE = re.compile(r":(hover|focus|focus-visible|focus-within|active|"
                         r"visited|target)\b")


class Cascade:
    """A page's stylesheet, matched once against its elements."""

    def __init__(self, soup, css, roots):
        self.roots = roots  # the palette's names: kept as names
        self.matched = {}  # id(el) -> [(spec, order, media, target, decls)]
        rules = [(s, d, None) for s, d, _ in parse_css(UA)]
        ua = len(rules)
        rules += parse_css(css)
        self.breaks = {0}
        for order, (sel_list, decls, media) in enumerate(rules):
            if media:
                self.breaks.add(media[1] if media[0] == "min" else
                                media[1] + 1)
            expanded = []
            for k, v, imp in decls:
                for ek, ev in (expand(k, v) if not k.startswith("--") else
                               [(k, v)]):
                    expanded.append((ek, ev, imp))
            for sel in split_top(sel_list):
                if not sel or INTERACTIVE.search(sel) or \
                        "data-theme" in sel:
                    continue
                target = "self"
                if re.search(r"::?(before|after)$", sel):
                    target = "before" if "before" in sel[-8:] else "after"
                    sel = re.sub(r"::?(before|after)$", "", sel).strip()
                if not sel:
                    continue
                spec = specificity(sel)
                if order < ua:
                    spec = (-1, 0, 0)  # under every rule of the page
                try:
                    els = soup.select(sel)
                except Exception:
                    continue
                for el in els:
                    self.matched.setdefault(id(el), []).append(
                        (spec, order, media, target, expanded))
        self.breaks = sorted(self.breaks)

    def declared(self, el, width, target="self"):
        """The winning declarations for an element at a screen width."""
        best = {}
        for spec, order, media, tgt, decls in self.matched.get(id(el), []):
            if tgt != target:
                continue
            if media and not (width >= media[1] if media[0] == "min" else
                              width <= media[1]):
                continue
            for k, v, imp in decls:
                key = (imp, spec, order)
                if k not in best or key >= best[k][0]:
                    best[k] = (key, v)
        inline = el.get("style") if target == "self" else None
        if inline:
            for d in split_top(inline, ";"):
                if ":" in d:
                    k, v = d.split(":", 1)
                    for ek, ev in (expand(k.strip().lower(), v.strip())
                                   if not k.strip().startswith("--") else
                                   [(k.strip(), v.strip())]):
                        best[ek] = (((False, (1, 0, 0, 0), 1 << 30)), ev)
        return {k: v for k, (_, v) in best.items()}


# ---- values --------------------------------------------------------------
def resolve_vars(value, env, roots, depth=0):
    """var(--x) followed to its value; a name of the palette is kept, $x."""
    def sub(m):
        name, fallback = m[1], m[2]
        if name in env:
            v = env[name]
            if v.startswith("$") or depth > 8:
                return v
            return resolve_vars(v, env, roots, depth + 1)
        if name in roots:
            return "$" + name[2:]
        return resolve_vars(fallback or "", env, roots, depth + 1)
    prev = None
    while prev != value:
        prev = value
        value = re.sub(r"var\(\s*(--[\w-]+)\s*(?:,\s*([^()]*(?:\([^()]*\))?"
                       r"[^()]*))?\)", sub, value)
    return value


def px(value, font, width, pct_of=None):
    """A length in pixels: px, em, rem, ch, vw; None for auto and the like."""
    value = value.strip()
    m = re.fullmatch(r"(-?[\d.]+)(px|em|rem|ch|vw|vh|%)?", value)
    if not m:
        cm = re.fullmatch(r"clamp\(([^,]+),([^,]+),([^)]+)\)", value)
        if cm:
            lo, mid, hi = (px(x, font, width) for x in cm.groups())
            if None in (lo, mid, hi):
                return None
            return max(lo, min(mid, hi))
        mm = re.fullmatch(r"min\(([^,]+),([^)]+)\)", value)
        if mm:
            a, b = (px(x, font, width, pct_of) for x in mm.groups())
            return None if None in (a, b) else min(a, b)
        return None
    n, unit = float(m[1]), m[2] or "px"
    if unit == "px":
        return n
    if unit == "em":
        return n * font
    if unit == "rem":
        return n * 16.5
    if unit == "ch":
        return n * font * 0.61  # a digit's width in Golos Text
    if unit == "vw":
        return n * width / 100
    if unit == "vh":
        return n * 8
    if unit == "%":
        return None if pct_of is None else n * pct_of / 100
    return None


def number(x):
    x = round(x, 2)
    return str(int(x)) if x == int(x) else str(x)


def color_value(v, current):
    """A colour as the app reads it: #rrggbb(aa), rgba(...), $name, mix()."""
    v = v.strip()
    if v in ("currentColor", "currentcolor"):
        return current
    m = re.fullmatch(r"color-mix\(in srgb\s*,\s*(.+)\)", v)
    if m:
        a, b = split_top(m[1])
        pa = re.search(r"([\d.]+)%", a)
        ca = re.sub(r"\s*[\d.]+%", "", a).strip()
        cb = re.sub(r"\s*[\d.]+%", "", b).strip()
        return (f"mix({color_value(ca, current)} "
                f"{pa[1] if pa else 50} {color_value(cb, current)})")
    return {"white": "#ffffff", "black": "#000000",
            "transparent": "transparent"}.get(v, v)


class Computer:
    """Every element's style at every width the stylesheet tells apart."""

    def __init__(self, cascade):
        self.c = cascade

    def compute(self, el, width, parent, target="self"):
        """The computed style: parent is the parent's (or None at the root)."""
        decl = self.c.declared(el, width, target)
        env = dict(parent["@env"]) if parent else {}
        for k, v in decl.items():
            # the palette itself, on :root, stays a name ($ink) for the app
            # to give the theme's shade
            if k.startswith("--") and not (parent is None and
                                            k in self.c.roots):
                env[k] = v
        cs = {"@env": env}
        base = parent or ROOT_DEFAULTS
        for k in INHERITED:
            cs[k] = base.get(k, ROOT_DEFAULTS[k])
        for k, v in decl.items():
            if k.startswith("--") or k not in KEEP:
                continue
            v = resolve_vars(v, env, self.c.roots)
            if v == "inherit":
                v = base.get(k, ROOT_DEFAULTS.get(k, ""))
            if v in ("initial", "unset"):
                v = ROOT_DEFAULTS.get(k) or DEFAULTS.get(k, "")
            cs[k] = v
        pfont = float(base.get("font-size", "16"))
        fs = cs.get("font-size", str(pfont))
        if fs.endswith("%"):
            font = pfont * float(fs[:-1]) / 100
        elif fs in ("smaller", "larger"):
            font = pfont * (0.83 if fs == "smaller" else 1.2)
        else:
            font = px(fs, pfont, width) or pfont
        cs["font-size"] = number(font)
        if cs.get("font-weight") in ("bold", "bolder"):
            cs["font-weight"] = "700"
        elif cs.get("font-weight") in ("normal", "lighter"):
            cs["font-weight"] = "400"
        lh = cs.get("line-height", "normal")
        if lh != "normal" and not re.fullmatch(r"[\d.]+", lh):
            p = px(lh, font, width)
            cs["line-height"] = number(p / font) if p else "normal"
        ls = cs.get("letter-spacing", "0")
        if ls == "normal":
            cs["letter-spacing"] = "0"
        elif not re.fullmatch(r"-?[\d.]+", ls):
            p = px(ls, font, width)
            cs["letter-spacing"] = number(p) if p is not None else "0"
        current = color_value(cs["color"], base.get("color", "#000000"))
        cs["color"] = current
        for k in list(cs):
            if k.startswith("@") or k in ("color", "font-size", "font-weight",
                                         "line-height", "letter-spacing"):
                continue
            v = cs[k]
            if k.endswith("-color") or k == "text-decoration-color":
                cs[k] = color_value(v, current)
            elif k in ("box-shadow",):
                cs[k] = v
            elif k in ("width", "height", "min-width", "max-width",
                       "max-height", "top", "left", "right", "bottom",
                       "row-gap", "column-gap", "border-radius",
                       "text-decoration-thickness") or \
                    k.startswith(("margin-", "padding-")) or \
                    (k.startswith("border-") and k.endswith("-width")):
                cs[k] = " ".join(
                    (number(p) if (p := px(x, font, width)) is not None
                     else x) for x in split_top(v, " ") if x)
        if "background-color" in cs:
            cs["background-color"] = color_value(cs["background-color"],
                                                 current)
        return cs
