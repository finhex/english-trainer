#!/usr/bin/env python3
"""
Make the illustrated guides in docs/ into the app's Docs tab.

    python3 content_pipeline/build_docs.py

Each guide is a page of its own - English and Russian - with Parts, cards,
examples and diagrams, styled and partly drawn by a script. The app shows
them the way it shows the book: a contents list with a search, and each
Part read as a chapter in the same reader. So every Part becomes one
chapter of Markdown in app/assets/docs.json, with
  - its headings and cards as numbered subsections (2.1, 2.2 ...), which the
    contents list and the search point into;
  - examples in italics, mistakes and corrections in red and green, and the
    guide's own colours for the parts of a sentence, the aspects and so on
    ({{#light/#dark:text}}, which the reader draws in the theme's one);
  - its diagrams as SVG, drawn by the page's own script (docs_diagrams.js,
    under node) and given the guide's colours for both themes.
Needs python3 with bs4 and lxml, and node.
"""
import copy
import json
import re
import subprocess
import sys
from pathlib import Path

from bs4 import BeautifulSoup, Comment, NavigableString, Tag
from lxml import etree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import docs_css  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
OUT = ROOT / "app" / "assets" / "docs.json"
PAGES = ROOT / "app" / "assets" / "docs_pages.json"
DIAGRAMS = Path(__file__).resolve().parent / "docs_diagrams.js"

# The guides in reading order - the blueprint of a sentence first, then the
# tenses, the passive, prepositions and conjunctions - and each one's ids:
# 3100-3199 for the first and so on, well clear of the book (1-947).
GUIDES = [
    ("sentence-structure", 3100),
    ("tenses-timeline", 3200),
    ("passive-voice", 3300),
    ("prepositions", 3400),
    ("conjunctions", 3500),
]

# The guides' own colour classes, and the colour each stands for.
ROLES = {
    "sentence-structure": {"s": "--c-s", "v": "--c-v", "o": "--c-o",
                           "c": "--c-c", "a": "--c-a"},
    "tenses-timeline": {"s": "--c-simple", "c": "--c-cont", "p": "--c-perf",
                        "pc": "--c-perfc"},
    "passive-voice": {"o": "--c-obj", "obj": "--c-obj", "a": "--c-act",
                      "act": "--c-act"},
    "prepositions": {"time": "--c-time", "place": "--c-place",
                     "dir": "--c-dir", "abs": "--c-abs"},
    "conjunctions": {"co": "--c-co", "sub": "--c-sub", "cor": "--c-cor",
                     "adv": "--c-adv"},
}

# Colours a diagram uses for the page behind it (the halo round a label):
# in the app that is the reader's own background, whatever the theme.
BACKGROUND = {"--bg", "--card", "--card-2", "--tl-bg"}

# An English example, wherever it sits.
EXAMPLE = {"en", "s-en", "e", "xg", "xb", "m"}
BLOCK = {"address", "article", "aside", "blockquote", "div", "dl", "figure",
         "footer", "header", "h1", "h2", "h3", "h4", "h5", "h6", "hr", "li",
         "main", "nav", "ol", "p", "section", "table", "ul", "svgref"}
NL = "\n"  # a line break inside a paragraph or a list item


def palette(html):
    """The guide's colours, light and dark, every var() resolved."""
    css = re.search(r"<style\b[^>]*>(.*?)</style>", html, re.S).group(1)
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    prop = re.compile(r"(--[\w-]+)\s*:\s*([^;}]+)")
    light = dict(prop.findall(re.search(r":root\s*\{(.*?)\}", css, re.S)[1]))
    for name, value in prop.findall(css):  # e.g. .tl{--tl-bg:var(--card)}
        light.setdefault(name, value)
    dark_root = re.search(
        r"prefers-color-scheme:\s*dark\)\s*\{\s*:root[^{]*\{(.*?)\}", css, re.S)
    dark = {**light, **dict(prop.findall(dark_root[1]))}

    def resolve(table):
        out = {}
        for name in table:
            value, seen = table[name].strip(), set()
            while (m := re.fullmatch(r"var\((--[\w-]+)\)", value)) and \
                    m[1] not in seen:
                seen.add(m[1])
                value = table.get(m[1], value).strip()
            out[name] = value
        return out

    return resolve(light), resolve(dark)


def draw_diagrams(script, soup):
    """The SVG the page's script puts into each figure, keyed by the figure."""
    selectors = re.findall(r"querySelectorAll\('([^']+)'\)", script)
    found = {sel: soup.select(sel) for sel in selectors}
    figures = {}
    for sel, figs in found.items():
        figures[sel] = []
        for fig in figs:
            host = fig if fig.has_attr("data-d") else fig.find_parent(
                attrs={"data-d": True})
            figures[sel].append({
                "attrs": {k: (" ".join(v) if isinstance(v, list) else v)
                          for k, v in fig.attrs.items()},
                "host": host["data-d"] if host else None,
                "caption": fig.find("figcaption") is not None,
            })
    run = subprocess.run(["node", str(DIAGRAMS)], input=json.dumps(
        {"script": script, "figures": figures}), capture_output=True,
        text=True, check=True)
    drawn = json.loads(run.stdout)
    out = {}
    for sel, figs in found.items():
        for fig, svg in zip(figs, drawn.get(sel, [])):
            if svg:
                out[id(fig)] = svg
    return out


def svg_block(svg, light, dark):
    """A diagram as the reader takes it: the colours it uses, light and dark,
    then the SVG - with what the reader's renderer does not do worked out
    here: currentColor given the colour it inherits, a label's halo (CSS
    paint-order) drawn as a copy of the label behind it."""
    svg = re.sub(r"&(?!#?\w+;)", "&amp;", svg)
    if "xmlns=" not in svg[:200]:
        svg = svg.replace("<svg", '<svg xmlns="http://www.w3.org/2000/svg"', 1)
    root = etree.fromstring(svg)
    keep = {"fill", "stroke", "stroke-width", "opacity", "fill-opacity",
            "stroke-opacity", "stroke-dasharray", "stroke-linejoin",
            "stroke-linecap", "font-size", "font-family", "font-weight",
            "text-anchor", "letter-spacing"}

    def walk(el, color):
        if not isinstance(el.tag, str):
            return
        style = {}
        for decl in (el.get("style") or "").split(";"):
            if ":" in decl:
                k, v = decl.split(":", 1)
                style[k.strip()] = v.strip()
        if "color" in style:
            color = style.pop("color")
        if el.get("color"):
            color = el.attrib.pop("color")
        halo = style.pop("paint-order", "").startswith("stroke")
        for k, v in style.items():
            if k in keep:
                el.set(k, v.removesuffix("px") if k != "font-family" else v)
        for k in ("style", "role", "aria-label", "aria-hidden"):
            el.attrib.pop(k, None)
        for k in ("fill", "stroke"):
            if el.get(k) == "currentColor":
                el.set(k, color or "var(--ink)")
        # a line has nothing to fill; left to the default, the app's renderer
        # draws a black hair under a dashed one
        if isinstance(el.tag, str) and el.tag.split("}")[-1] in (
                "line", "polyline") and not el.get("fill"):
            el.set("fill", "none")
        # one family, one the app has: a list would be taken as one name
        if el.get("font-family"):
            fam = el.get("font-family").lower()
            el.set("font-family", "JetBrains Mono" if "mono" in fam else
                   "Bitter" if "serif" in fam and "sans" not in fam else
                   "Golos Text")
        if halo and el.get("stroke"):
            back = copy.deepcopy(el)
            back.set("fill", "none")
            back.set("stroke-linejoin", "round")
            el.addprevious(back)
            for k in ("stroke", "stroke-width", "stroke-linejoin"):
                el.attrib.pop(k, None)
        for child in el:
            walk(child, color)

    walk(root, None)
    for el in root.iter():
        if isinstance(el.tag, str) and el.tag.startswith("{"):
            el.tag = el.tag.split("}", 1)[1]
    text = etree.tostring(root, encoding="unicode")
    text = text.replace(' xmlns="http://www.w3.org/2000/svg"', "", 1)
    text = '<svg xmlns="http://www.w3.org/2000/svg"' + text[4:]
    lines = []
    for name in sorted(set(re.findall(r"var\((--[\w-]+)\)", text))):
        if name in BACKGROUND:
            lines.append(f"{name} @bg @bg")
        else:
            lines.append(f"{name} {light.get(name, '#888888')} "
                         f"{dark.get(name, '#888888')}")
    return "```svg\n" + "\n".join(lines + [text]) + "\n```"


def root_names(html):
    """The palette: the colours named on :root, which stay names."""
    css = re.search(r"<style\b[^>]*>(.*?)</style>", html, re.S).group(1)
    root = re.search(r":root\s*\{(.*?)\}", re.sub(r"/\*.*?\*/", "", css,
                                                  flags=re.S), re.S)[1]
    return set(re.findall(r"(--[\w-]+)\s*:", root))


def corrections_on_their_line(soup):
    """'✗ wrong → ✓ right': the right one starts a line of its own, in place
    of the arrow - whether the two are in one text or in two spans."""
    texts = [t for t in soup.find_all(string=True)
             if not isinstance(t, Comment) and t.parent is not None and
             t.parent.name not in ("script", "style")]
    for i, t in enumerate(texts):
        s = str(t)
        nxt = next((str(x) for x in texts[i + 1:] if str(x).strip()), "")
        if re.search(r"→\s*$", s) and nxt.lstrip().startswith("✓"):
            s = re.sub(r"\s*→\s*$", "\u2028", s)
        s = re.sub(r"\s*→\s*(?=✓)", "\u2028", s)
        if "\u2028" not in s:
            continue
        nodes = []
        for k, piece in enumerate(s.split("\u2028")):
            if k:
                nodes.append(soup.new_tag("br"))
            if piece:
                nodes.append(NavigableString(piece))
        t.replace_with(*nodes)


def numbered(section):
    """A Part's subsections in order - the cards, entries and headings the
    contents list numbers 2.1, 2.2 ... (the same as Guide.heading does)."""
    out = []
    for el in section.find_all(True):
        cls = set(el.get("class", []))
        if el.name == "article" and cls & {"card", "pc"}:
            out.append(el)
        elif el.name == "div" and "w" in cls and el.find(class_="w-h"):
            out.append(el)
        elif el.name == "h3" and not el.find_parent("article",
                                                    class_="card"):
            out.append(el)
    return out


class Page:
    """One guide in one language as it looks: every element with its style,
    for the app to draw (lib/docs/doc_view.dart)."""

    def __init__(self, slug, html, light, dark):
        self.light, self.dark = light, dark
        css = re.search(r"<style\b[^>]*>(.*?)</style>", html, re.S).group(1)
        script = "\n".join(re.findall(r"<script\b[^>]*>(.*?)</script>",
                                      html, re.S))
        body = re.sub(r"<script\b.*?</script>|<style\b.*?</style>", "", html,
                      flags=re.S)
        self.svgs = []

        def keep(m):
            self.svgs.append(m[0])
            return f'<svg data-i="{len(self.svgs) - 1}"></svg>'

        body = re.sub(r"<svg\b.*?</svg>", keep, body, flags=re.S)
        self.soup = BeautifulSoup(body, "lxml")
        corrections_on_their_line(self.soup)
        if script:
            drawn = draw_diagrams(script, self.soup)
            for fig in self.soup.find_all("figure"):
                if id(fig) in drawn:
                    self.svgs.append(drawn[id(fig)])
                    tag = self.soup.new_tag("svg")
                    tag["data-i"] = str(len(self.svgs) - 1)
                    fig.insert(0, tag)
        self.cascade = docs_css.Cascade(self.soup, css, root_names(html))
        self.computer = docs_css.Computer(self.cascade)
        self.tiers = self.cascade.breaks
        self.styles, self._index = [], {}
        self._cs = {}
        self.counters = {}

    def styled(self, el):
        """An element's computed style at every width, its parents' first."""
        if id(el) in self._cs:
            return self._cs[id(el)]
        parent = el.parent if isinstance(el.parent, Tag) and \
            el.parent.name != "[document]" else None
        pcs = self.styled(parent) if parent is not None else None
        cs = {w: self.computer.compute(el, w, pcs[w] if pcs else None)
              for w in self.tiers}
        self._cs[id(el)] = cs
        return cs

    def style_id(self, d):
        key = json.dumps(d, sort_keys=True, ensure_ascii=False)
        if key not in self._index:
            self._index[key] = len(self.styles)
            self.styles.append(d)
        return self._index[key]

    def widths(self, cs, pcs, full=False):
        """[[width, style], ...]: the style from each width on, only where it
        changes; inherited properties only where they differ from the
        parent's (all of them for a root, full)."""
        out = []
        for w in self.tiers:
            d = {}
            for k, v in cs[w].items():
                if k.startswith("@") or k == "content":
                    continue
                if k in docs_css.INHERITED:
                    if full or pcs is None or pcs[w].get(k) != v:
                        d[k] = v
                elif v != docs_css.DEFAULTS.get(k) and v not in ("", None):
                    d[k] = v
            sid = self.style_id(d)
            if not out or out[-1][1] != sid:
                out.append([w, sid])
        return out

    def before(self, el, cs):
        """The ::before of an element, if it draws anything."""
        if not any(t == "before" for *_, t, _ in
                   self.cascade.matched.get(id(el), [])):
            return None
        bcs = {w: self.computer.compute(el, w, cs[w], "before")
               for w in self.tiers}
        content = bcs[self.tiers[0]].get("content", "none")
        if content in ("none", "normal"):
            return None
        m = re.fullmatch(r"counter\(([\w-]+)\)", content)
        if m:
            text = str(self.counters.get(m[1], 0))
        else:
            text = "".join(re.findall(r'"([^"]*)"|\'([^\']*)\'', content)
                           and [a or b for a, b in re.findall(
                               r'"([^"]*)"|\'([^\']*)\'', content)])
        return {"c": text, "w": self.widths(bcs, cs)}

    def count(self, el):
        """counter-reset / counter-increment, in document order."""
        decl = self.cascade.declared(el, 0)
        for name in re.findall(r"([\w-]+)", decl.get("counter-reset", "")):
            if not name.isdigit():
                self.counters[name] = 0
        for name in re.findall(r"([\w-]+)", decl.get("counter-increment",
                                                       "")):
            if not name.isdigit():
                self.counters[name] = self.counters.get(name, 0) + 1

    def node(self, el, anchors, full=False):
        cs = self.styled(el)
        if all(cs[w].get("display") == "none" for w in self.tiers):
            return None
        parent = el.parent if isinstance(el.parent, Tag) else None
        pcs = self.styled(parent) if parent is not None and \
            parent.name != "[document]" else None
        self.count(el)
        out = {"t": el.name, "w": self.widths(cs, pcs, full)}
        if id(el) in anchors:
            out["id"] = anchors[id(el)]
        if el.name == "svg":
            block = svg_block(self.svgs[int(el["data-i"])], self.light,
                              self.dark)
            out["x"] = block[len("```svg\n"):-len("\n```")]
            return out
        for k in ("colspan", "rowspan"):
            if el.get(k):
                out[k] = int(el[k])
        b = self.before(el, cs)
        if b:
            out["b"] = b
        kids = []
        for ch in el.children:
            if isinstance(ch, Comment):
                continue
            if isinstance(ch, NavigableString):
                text = str(ch)
                if cs[self.tiers[0]].get("white-space", "normal") not in (
                        "pre", "pre-wrap"):
                    text = re.sub(r"\s+", " ", text)
                if text:
                    kids.append(text)
            elif isinstance(ch, Tag):
                n = self.node(ch, anchors)
                if n:
                    kids.append(n)
        if kids:
            out["k"] = kids
        return out

    def parts(self):
        """Each Part's page: its section (the first with the guide's opening
        above it), drawn from the page's root down."""
        hero = self.soup.find(class_="hero")
        out = []
        for sec in self.soup.select("section.part"):
            nums = numbered(sec)
            num = re.match(r"\S+\s+(\S+)", sec.find(class_="part-num")
                           .get_text(" ", strip=True))[1]
            anchors = {id(el): f"{num}.{k}" for k, el in enumerate(nums, 1)}
            top = []
            if hero is not None and not out:
                top.append(self.node(hero, {}, full=True))
            top.append(self.node(sec, anchors, full=True))
            out.append([t for t in top if t])
        return out


class Guide:
    """One guide in one language, turned into chapters."""

    def __init__(self, slug, html):
        self.slug = slug
        self.roles = ROLES[slug]
        self.light, self.dark = palette(html)
        script = "\n".join(re.findall(r"<script\b[^>]*>(.*?)</script>", html,
                                      re.S))
        html = re.sub(r"<script\b.*?</script>", "", html, flags=re.S)
        # the page's own SVGs, kept as written: an HTML parser would lower
        # the case of viewBox and the like
        self.svgs = []

        def keep(m):
            self.svgs.append(m[0])
            return f'<svgref data-i="{len(self.svgs) - 1}"></svgref>'

        html = re.sub(r"<svg\b.*?</svg>", keep, html, flags=re.S)
        self.soup = BeautifulSoup(html, "lxml")
        corrections_on_their_line(self.soup)
        self.drawn = draw_diagrams(script, self.soup) if script else {}
        self.num = ""  # the Part being made, for its subsections' numbers
        self.k = 0

    # ---- colours -----------------------------------------------------------
    def tint(self, var, text):
        text = text.strip()
        if not text:
            return ""
        light, dark = self.light.get(var), self.dark.get(var)
        if not (light and dark and light.startswith("#")):
            return f"**{esc(text)}**"
        return "{{" + f"{light}/{dark}:{esc(text)}" + "}}"

    def role(self, el):
        """The colour an element carries: its class or its style's colour."""
        m = re.search(r"color\s*:\s*var\((--[\w-]+)\)", el.get("style", ""))
        if m:
            return m[1]
        for c in el.get("class", []):
            if c in self.roles:
                return self.roles[c]
        return None

    # ---- inline ------------------------------------------------------------
    def inline(self, node, it=False, bd=False, cell=False):
        out = []
        for ch in node.children:
            if isinstance(ch, Comment):
                continue
            if isinstance(ch, NavigableString):
                out.append(esc(re.sub(r"\s+", " ", str(ch)), cell))
                continue
            if not isinstance(ch, Tag):
                continue
            name, cls = ch.name, set(ch.get("class", []))
            if name in ("script", "style", "svgref", "figure") or \
                    cls & {"tc", "part-tc"}:
                continue
            if name == "br":
                out.append(" · " if cell else NL)
            elif cls & {"xb", "wrong"}:
                out.append(f" ✗ !!{plain(ch)}!! ")
            elif "xg" in cls:
                out.append(f" ✓ ++{plain(ch)}++ ")
            elif (var := self.role(ch)) and (name in ("b", "span", "strong")
                                              or cls & {"k", "rt", "chip"}):
                out.append(self.tint(var, plain(ch)))
            elif cls & EXAMPLE:
                inner = self.inline(ch, True, bd, cell)
                out.append(inner if it else wrap("*", inner))
            elif name in ("b", "strong", "u") or "u" in cls:
                inner = self.inline(ch, it, True, cell)
                out.append(inner if bd else wrap("**", inner))
            elif name in ("i", "em"):
                inner = self.inline(ch, True, bd, cell)
                out.append(inner if it else wrap("*", inner))
            elif "mono" in cls or name == "code":
                out.append(wrap("`", plain(ch).replace("`", "'")))
            else:
                out.append(self.inline(ch, it, bd, cell))
        return "".join(out)

    def text(self, node, cell=False):
        return tidy(self.inline(node, cell=cell))

    # ---- blocks ------------------------------------------------------------
    def blocks(self, node):
        """The Markdown blocks a node's content makes, in order."""
        out, run = [], []

        def flush():
            if run:
                holder = BeautifulSoup("<p></p>", "lxml").p
                text = tidy("".join(self.inline_one(x) for x in run))
                if text:
                    out.append(para(text))
                run.clear()

        for ch in node.children:
            if isinstance(ch, Tag) and (ch.name in BLOCK):
                flush()
                out.extend(self.block(ch))
            elif isinstance(ch, (Tag, NavigableString)) and \
                    not isinstance(ch, Comment):
                run.append(ch)
        flush()
        return out

    def inline_one(self, x):
        if isinstance(x, NavigableString):
            return esc(re.sub(r"\s+", " ", str(x)))
        wrapper = BeautifulSoup("<span></span>", "lxml").span
        wrapper.append(copy.copy(x))
        return self.inline(wrapper)

    def heading(self, title):
        self.k += 1
        return f"### {self.num}.{self.k} {title}"

    def figure(self, fig):
        out = []
        svg = self.drawn.get(id(fig))
        ref = fig.find("svgref")
        if svg is None and ref is not None:
            svg = self.svgs[int(ref["data-i"])]
        if svg:
            out.append(svg_block(svg, self.light, self.dark))
        cap = fig.find("figcaption")
        if cap and (text := self.text(cap)):
            out.append(para(text))
        return out

    def block(self, el):
        name, cls = el.name, set(el.get("class", []))
        if name in ("nav", "footer", "script", "style", "h1", "h2") or \
                cls & {"part-head", "rail", "eyebrow"}:
            return []
        if name == "svgref":
            return [svg_block(self.svgs[int(el["data-i"])], self.light,
                              self.dark)]
        if name == "figure":
            return self.figure(el)
        if name == "h3":
            return [self.heading(self.text(el))]
        if name in ("h4", "h5", "h6"):
            return [f"#### {self.text(el)}"]
        if name == "p":
            text = self.text(el)
            if not text:
                return []
            if cls & {"bd-cap"}:
                return [para(f"%%{plain(el)}%%")]
            return [para(text)]
        if name in ("ul", "ol"):
            return [self.listing(el)]
        if name == "table":
            return [self.table(el)]
        if name == "hr":
            return ["---"]
        if name == "article" and "pc" in cls:
            return self.preposition(el)
        if name == "article" and "card" in cls:
            return self.card(el)
        if "w" in cls and el.find(class_="w-h"):
            return self.word(el)
        if cls & {"native", "note"}:
            return [quote(self.boxed(el))]
        if "warn" in cls:
            return [quote([para(self.text(el))])]
        if "fq" in cls:
            return self.question(el)
        if "dp" in cls:
            return [self.contrast(el)]
        if "pair" in cls:
            return [self.pair(el)]
        if cls & {"pline"}:
            tag = el.find(class_="tag")
            sentence = el.find(class_="s-en")
            return [f"- %%{plain(tag)}%%  " + wrap(
                "*", self.inline(sentence, True)) if tag and sentence else
                para(self.text(el))]
        if "bd" in cls and el.find(class_="piece"):
            return [self.pieces(el)]
        if "piece" in cls:
            return [self.pieces_of([el])]
        if "legend" in cls:
            return self.legend(el)
        if "chips" in cls or "markers" in cls:
            chips = [self.chip(c) for c in el.find_all(class_=["chip", "mk"])]
            return [para(" · ".join(c for c in chips if c))]
        if "formulas" in cls:
            return [self.formulas(el)]
        if "cell" in cls and el.find(class_="w"):
            return self.scale_cell(el)
        if cls & {"sub", "pc-sub", "native-sub", "note-sub", "native-h",
                  "note-h", "hd", "dp-t", "cmp-head"} and not el.find(
                      ["p", "h3", "ul"]):
            return [para(f"**{tidy(self.inline(el, bd=True))}**")]
        if cls & {"native-think"}:
            return [para(self.text(el))]
        if cls & {"lab", "card-ru", "card-kicker"}:
            return [para(f"%%{plain(el)}%%")]
        if cls & {"x"}:
            return [para(self.text(el, cell=True))]
        # a container: what it holds
        return self.blocks(el)

    # ---- the guides' components ------------------------------------------
    def card(self, el):
        """A tense or a passive form: its name, what it is, the formula, the
        timeline, then what it means and the sentences."""
        title = el.find("h3")
        out = [self.heading(self.text(title))]
        notes = [plain(x) for x in el.find_all(class_=["card-kicker",
                                                       "card-ru"])]
        if notes:
            out.append(para(f"%%{' — '.join(n for n in notes if n)}%%"))
        for part in el.children:
            if not isinstance(part, Tag):
                continue
            if "card-top" in part.get("class", []):
                for f in part.find_all(class_="formulas"):
                    out.append(self.formulas(f))
            else:
                out.extend(self.block(part))
        return out

    def formulas(self, el):
        rows = []
        for line in el.find_all("div", recursive=False):
            spans = [c for c in line.children if isinstance(c, Tag)]
            if len(spans) >= 2 and spans[0].name == "span":
                rows.append([plain(spans[0]),
                             tidy("".join(self.inline_one(s)
                                          for s in spans[1:]))])
            elif "f" in line.get("class", []) or "m" in line.get("class", []):
                rows.append([self.text(line, cell=True)])
            else:
                rows.append([self.text(line, cell=True)])
        width = max((len(r) for r in rows), default=1)
        if width == 1:
            return "\n".join("- " + r[0] for r in rows if r[0])
        return table([[""] * width] + [r + [""] * (width - len(r))
                                         for r in rows])

    def preposition(self, el):
        """A preposition's card: the word and its picture, then the image,
        every meaning, where it is not used, and the mistakes."""
        head = el.find(class_="pc-h")
        word = plain(head.find(class_="pc-w")) if head else ""
        gloss = plain(head.find(class_="pc-ru")) if head else ""
        out = [self.heading(f"{word} — {gloss}" if gloss else word)]
        fig = el.find("figure", recursive=False)
        if fig:
            out.extend(self.figure(fig))
        for part in el.children:
            if not isinstance(part, Tag) or part is fig:
                continue
            for x in part.children if part.name == "div" and not part.get(
                    "class") else [part]:
                if isinstance(x, Tag) and "pc-h" not in x.get("class", []):
                    out.extend(self.block(x))
        return out

    def word(self, el):
        """A conjunction's entry: the word and its relation, then the rest."""
        head = el.find(class_="w-h")
        word = plain(head.find(class_="w-word"))
        rel = plain(head.find(class_="w-rel"))
        out = [self.heading(f"{word} — {rel}" if rel else word)]
        for part in el.children:
            if isinstance(part, Tag) and part is not head:
                out.extend(self.block(part))
        return out

    def scale_cell(self, el):
        out = []
        fig = el.find("figure")
        if fig:
            out.extend(self.figure(fig))
        w = el.find(class_="w")
        d = el.find(class_="d")
        x = el.find(class_="x")
        line = f"**{plain(w)}** — {self.text(d)}" if d else f"**{plain(w)}**"
        if x:
            line += NL + "*" + self.text(x, cell=True).strip("*") + "*"
        out.append(para(line))
        return out

    def boxed(self, el):
        """A native speaker's trigger, or a note: its parts, in a box."""
        out = []
        for ch in el.children:
            if isinstance(ch, Tag):
                out.extend(self.block(ch))
            elif isinstance(ch, NavigableString) and ch.strip():
                out.append(para(esc(ch.strip())))
        return out

    def question(self, el):
        q, a = el.find(class_="q"), el.find(class_="a")
        out = []
        if q:
            out.append(para(f"**{tidy(self.inline(q, bd=True))}**"))
        if a:
            out.extend(self.blocks(a) if a.find(BLOCK - {"svgref"}) else
                       [para(self.text(a))])
        return out

    def contrast(self, el):
        """One side of a pair people confuse: what, an example, the thought."""
        t = el.find(class_="dp-t")
        s = el.find(class_="s-en")
        th = el.find(class_="dp-th")
        var = self.role(el) or (self.roles.get(el.get("data-a", "")))
        name = plain(t) if t else ""
        head = self.tint(var, name) if var else f"**{esc(name)}**"
        lines = [head]
        if s:
            lines.append(wrap("*", self.inline(s, True)))
        if th:
            lines.append(self.text(th))
        return "- " + NL.join(x for x in lines if x).replace(NL, "  \n  ")

    def pair(self, el):
        lines = []
        for ch in el.find_all("div", recursive=False):
            c = set(ch.get("class", []))
            m = ch.find(class_="m")
            if "er" in c:
                lines.append(f"✗ !!{plain(m or ch).lstrip('✗ ')}!!")
            elif "ok" in c:
                lines.append(f"✓ ++{plain(m or ch).lstrip('✓ ')}++")
            else:
                lines.append(self.text(ch))
        return para(NL.join(lines))

    def pieces(self, el):
        return self.pieces_of(el.find_all(class_="piece"))

    def pieces_of(self, pieces):
        """A sentence taken apart: each piece's role over its words."""
        heads, words = [], []
        for p in pieces:
            var = self.role(p)
            label = plain(p.find(class_="pl")) if p.find(class_="pl") else ""
            heads.append(self.tint(var, label) if var else esc(label))
            pt = p.find(class_="pt")
            words.append(f"**{esc(plain(pt))}**" if pt else "")
        return table([heads, words])

    def legend(self, el):
        out = []
        items = el.find_all(class_="lg")
        if not items:  # the roles' colours: S — Subject, V — Verb ...
            chips = [self.chip(c) for c in el.find_all(class_=["rt", "chip"])]
            return [para(" · ".join(c for c in chips if c))]
        for lg in items:
            fig = lg.find("figure")
            ref = lg.find("svgref")
            if fig:
                out.extend(self.figure(fig))
            elif ref:
                out.append(svg_block(self.svgs[int(ref["data-i"])],
                                     self.light, self.dark))
            t, d = lg.find(class_="t"), lg.find(class_="d")
            out.append(para(f"**{plain(t)}** — {self.text(d)}" if t and d
                            else self.text(lg)))
        return out

    def chip(self, c):
        var = self.role(c)
        text = plain(c)
        if not text:
            return ""
        return self.tint(var, text) if var else f"=={esc(text)}=="

    def listing(self, el, depth=0):
        ordered = el.name == "ol"
        items = []
        for n, li in enumerate(el.find_all("li", recursive=False), 1):
            cls = set(el.get("class", []))
            if "mn" in cls:  # a meaning: its name, its examples, a note
                t, x, d = (li.find(class_=k) for k in ("mn-t", "mn-x", "mn-d"))
                lines = [f"**{plain(t)}**" if t else "",
                         wrap("*", self.inline(x, True)) if x else "",
                         self.text(d) if d else ""]
            elif "sigex" in cls:  # a signal word, then it in a sentence
                sw, s = li.find(class_="sw"), li.find(class_="s-en")
                lines = [f"=={plain(sw)}==" + (
                    " — " + wrap("*", self.inline(s, True)) if s else "")]
            elif "usex" in cls and li.find(class_="u"):
                u, s = li.find(class_="u"), li.find(class_="s-en")
                lines = [f"%%{plain(u)}%%",
                         wrap("*", self.inline(s, True)) if s else ""]
            else:
                lines, run = [], []
                for ch in li.children:
                    if isinstance(ch, Tag) and ch.name in ("ul", "ol"):
                        continue
                    if isinstance(ch, Tag) and ch.name == "div":
                        if run:
                            lines.append(tidy("".join(self.inline_one(x)
                                                      for x in run)))
                            run = []
                        if set(ch.get("class", [])) & EXAMPLE:
                            lines.append(wrap("*", self.inline(ch, True)))
                        else:
                            lines.append(self.text(ch))
                    elif isinstance(ch, (Tag, NavigableString)) and \
                            not isinstance(ch, Comment):
                        if isinstance(ch, Tag) and set(ch.get("class", [])) & \
                                {"wy2", "xb", "xg"}:
                            if run:
                                lines.append(tidy("".join(
                                    self.inline_one(x) for x in run)))
                                run = []
                            lines.append(tidy(self.inline_one(ch)))
                        else:
                            run.append(ch)
                if run:
                    lines.append(tidy("".join(self.inline_one(x)
                                              for x in run)))
            lines = [x for x in lines if x]
            if not lines:
                continue
            mark = f"{n}. " if ordered else "- "
            pad = " " * (len(mark) + depth)
            # a line break within a line (a correction under its mistake)
            # breaks there too, indented as the item's lines are
            body = ("  \n" + pad).join(
                x.replace(NL, "  \n" + pad) for x in lines)
            item = " " * depth + mark + safe_start(body)
            for sub in li.find_all(["ul", "ol"], recursive=False):
                item += "\n" + self.listing(sub, depth + len(mark))
            items.append(item)
        return "\n".join(items)

    def table(self, el):
        rows = []
        for tr in el.find_all("tr"):
            cells = []
            for td in tr.find_all(["th", "td"], recursive=False):
                parts = [self.text(x, cell=True) for x in td.children
                         if isinstance(x, Tag) and x.name == "div"]
                # parts the page shows one under the other (.asp and its
                # gloss .asp-ru) kept apart: "Simple — факт, целиком", not
                # "Simpleфакт, целиком"
                kids = [x for x in td.children
                        if isinstance(x, Tag) or str(x).strip()]
                if not parts and len(kids) > 1 and all(
                        isinstance(x, Tag) and x.name in ("span", "div") and
                        x.get("class") for x in kids):
                    parts = [self.text(x, cell=True) for x in kids]
                    text = " — ".join(p for p in parts if p)
                else:
                    text = " · ".join(p for p in parts if p) if parts else \
                        self.text(td, cell=True)
                cells.append(text)
            if "no" in tr.get("class", []) and cells:
                cells[0] = f"✗ {cells[0]}"
            if cells:
                rows.append(cells)
        if not rows:
            return ""
        if not el.find("thead") and not el.find("th"):
            rows.insert(0, [""] * len(rows[0]))
        return table(rows)

    # ---- the whole guide ---------------------------------------------------
    def parts(self):
        hero = self.soup.find(class_="hero")
        intro = []
        if hero:
            for x in hero.find_all(class_=["eyebrow"]):
                intro.append(para(f"%%{plain(x)}%%"))
            for x in hero.find_all(class_=["lede"]):
                intro.append(para(self.text(x)))
            for x in hero.find_all(class_="chips"):
                intro.extend(self.block(x))
        out = []
        for sec in self.soup.select("section.part"):
            head = plain(sec.find(class_="part-num"))
            m = re.match(r"(?:Part|Часть|Appendix|Приложение)\s+(\S+)"
                         r"(?:\s*·\s*(.+))?", head)
            self.num, self.k = m[1], 0
            tag = m[2] or ""
            title = plain(sec.find("h2"))
            if tag and not head.startswith(("Appendix", "Приложение")) and \
                    tag.lower() not in title.lower():
                title = f"{tag} · {title}"
            body = []
            if not out:
                body.extend(intro)
            lede = sec.find(class_="part-lede")
            for ch in sec.children:
                if isinstance(ch, Tag) and ch is not lede:
                    body.extend(self.block(ch))
            if lede:
                body.insert(len(intro) if not out else 0,
                            para(self.text(lede)))
            md = "\n\n".join(b for b in body if b and b.strip())
            out.append({"num": self.num, "title": title, "md": md})
        return out

    @property
    def title(self):
        return plain(self.soup.find("h1"))


# ---- Markdown helpers ------------------------------------------------------
def plain(el):
    return re.sub(r"\s+", " ", el.get_text(" ")).strip() if el else ""


def esc(text, cell=False):
    text = text.replace("\\", "\\\\")
    for ch in "*_`[]":
        text = text.replace(ch, "\\" + ch)
    for pair in ("==", "%%", "!!", "++", "{{", "}}"):
        text = text.replace(pair, pair[0] + "​" + pair[1])
    if cell:
        text = text.replace("|", "/")
    return text


def wrap(mark, inner):
    """Emphasis around text, its spaces kept outside the marks."""
    core = inner.strip()
    # a bold comma between words could not even be bold: Markdown takes its
    # marks for plain asterisks there
    if not core or not re.search(r"\w", core):
        return inner
    lead = inner[:len(inner) - len(inner.lstrip())]
    trail = inner[len(inner.rstrip()):]
    return f"{lead}{mark}{core}{mark}{trail}"


def tidy(text):
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r" *\n *", "\n", text)
    text = re.sub(r"\*\*\*\*", "", text)  # **a****b** -> **ab**
    text = re.sub(r" ([,.;:!?)])", r"\1", text) if False else text
    return text.strip()


def safe_start(text):
    """Text that starts like a list or a heading would be read as one."""
    if re.match(r"\d+[.)]\s", text):
        return re.sub(r"^(\d+)([.)])", r"\1\\\2", text)
    if re.match(r"[-+>#]\s", text):
        return "\\" + text
    return text


def para(text):
    return safe_start(text.strip()).replace(NL, "  \n")


def quote(blocks):
    lines = []
    for b in blocks:
        if lines:
            lines.append(">")
        lines.extend("> " + x if x else ">" for x in b.split("\n"))
    return "\n".join(lines)


def table(rows):
    width = max(len(r) for r in rows)
    rows = [[c.replace("\n", " · ") for c in r] + [""] * (width - len(r))
            for r in rows]
    out = ["| " + " | ".join(rows[0]) + " |",
           "|" + "---|" * width]
    out += ["| " + " | ".join(r) + " |" for r in rows[1:]]
    return "\n".join(out)


def main():
    lessons, parts_ru = [], {}
    pages = {"palettes": {}, "styles": {}, "pages": {}}
    for slug, base in GUIDES:
        en = Guide(slug, (DOCS / f"english-{slug}-en.html").read_text("utf-8"))
        ru = Guide(slug, (DOCS / f"english-{slug}-ru.html").read_text("utf-8"))
        en_parts, ru_parts = en.parts(), ru.parts()
        if len(en_parts) != len(ru_parts):
            sys.exit(f"{slug}: {len(en_parts)} Parts in English, "
                     f"{len(ru_parts)} in Russian")
        parts_ru[en.title] = ru.title
        light, dark = en.light, en.dark
        pages["palettes"][slug] = {
            "light": {k[2:]: v for k, v in light.items()},
            "dark": {k[2:]: v for k, v in dark.items()}}
        looks = {}
        for lang in ("en", "ru"):
            page = Page(slug, (DOCS / f"english-{slug}-{lang}.html")
                        .read_text("utf-8"), light, dark)
            looks[lang] = page.parts()
            pages["styles"][f"{slug}/{lang}"] = page.styles
        for i, (e, r) in enumerate(zip(en_parts, ru_parts)):
            pages["pages"][str(base + i)] = {
                "doc": slug, "en": looks["en"][i], "ru": looks["ru"][i]}
            lessons.append({
                "id": base + i, "ord": base + i, "part": en.title,
                "num": e["num"], "title": e["title"], "titleRu": r["title"],
                "grammarMd": e["md"], "grammarMdRu": r["md"],
                "uniqueSentences": 0, "level": 0, "levelName": "",
                "section": "doc",
            })
        print(f"{slug:20} {len(en_parts):3} parts  "
              f"{sum(len(p['md']) for p in en_parts):7} / "
              f"{sum(len(p['md']) for p in ru_parts):7} chars  "
              f"{len(en.drawn) + len(en.svgs):3} diagrams")
    OUT.write_text(json.dumps({"lessons": lessons, "partsRu": parts_ru},
                              ensure_ascii=False, indent=1) + "\n", "utf-8")
    PAGES.write_text(json.dumps(pages, ensure_ascii=False,
                                separators=(",", ":")), "utf-8")
    print(f"{len(lessons)} chapters -> {OUT.relative_to(ROOT)}, "
          f"their pages -> {PAGES.relative_to(ROOT)} "
          f"({PAGES.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
