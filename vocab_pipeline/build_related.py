#!/usr/bin/env python3
"""Related words for a word's page: its five rows - Same meaning, Opposite,
Word family, Same topic, Goes with - each a list of other words of the
vocabulary, best first.

    vocab_pipeline/.venv/bin/python -I vocab_pipeline/build_related.py

Writes app/assets/related.json ({word: {"syn": [...], "opp": [...], "fam":
[...], "topic": [...], "with": [...]}}, empty rows left out) and
app/assets/frequency.json (the vocabulary, most common first, for a list's
"Common first"), and prints a report: how many words get each row, and the
rows of fifty words to look over.

Sources, each a vote:
  - Open English WordNet 2025 (~/tools/dicts/oewn, CC BY 4.0): words of a
    meaning (synset), opposites, derivations, the kind of thing a word is
    and what else is of that kind, parts and wholes, subjects (domain).
  - English Wiktionary as extracted by wiktextract (kaikki, CC BY-SA):
    synonyms and antonyms of each meaning, derived and related terms,
    hypernyms, hyponyms, coordinate terms.
  - The app's own dictionaries (app/assets/<dictionary>/): Yandex's
    synonyms, antonyms and related words, Diki's synonyms and opposites,
    WooordHunt's synonyms and related words, Cambridge's derived forms and
    related words.
  - MorphyNet (~/tools/dicts/morphynet, CC BY-SA 3.0): word families.
  - ConceptNet 5.7 (~/tools/dicts/conceptnet-5.7, CC BY-SA 4.0): what goes
    with a word - coffee: cup, morning - from its crowd-sourced facts.
  - CEFR-J's topics (wordlists/cefrj-main.csv): Food and drink, Travel...
  - The Small World of Words English association norms, SWOW-EN18
    (~/tools/dicts/swow, De Deyne et al. 2019, CC BY-NC-ND 3.0, used with
    the project's permission): what about 300 people said first for each
    of 12,000 words - Goes with.
  - The Datamuse API, harvested once with Datamuse's permission
    (harvest_datamuse.py -> ~/tools/dicts/datamuse): adjectives said of a
    noun and nouns an adjective is said of - Goes with; words met in the
    same text and "means like" - votes.
  - Princeton WordNet 3.1's SemCor counts (~/tools/dicts/wn31, index.sense):
    how often each meaning was met in tagged text.
  - LDNOOBW, the List of Dirty, Naughty, Obscene and Otherwise Bad Words
    (~/tools/dicts/ldnoobw, CC BY 4.0): words kept out of other words' rows.

What the raw links got wrong, and the rules here:
  - A word's own forms were related words ("begin": began, begun) and
    another word's forms stood for it ("begin": opposite "broke, broken,
    breaking"): a form is folded into its word - unless the form is a word
    of its own in WordNet ("broken", adjective) - and a word's own forms are
    never in its rows (they are on its page already).
  - Look-alikes passed for a family ("apple": apply, applied; MorphyNet's
    "moon": month): a family link needs a source that knows words' families
    (WordNet, Cambridge, MorphyNet, Wiktionary) and the two spelled alike.
  - One dictionary's say-so is not enough for a synonym or an opposite:
    WordNet's or Wiktionary's, or two others'.
  - Meanings mixed ("fast": quick and firm and eat): a word's commoner
    meanings come first - WordNet and Wiktionary list them in that order -
    so its rows start with the words of its usual meaning, its first
    meaning's first ("qualified": certified, before restricted).
  - A word's main part of speech was the vocabulary's first, and a rare
    one's meanings counted as its own: "heel" is a noun 98% of the time -
    its verb, a ship heeling over, had "list" for a synonym - and "dog" a
    noun, not "chase", "harass". The frequency list's counts of each word
    by part of speech say which are its main ones and which it seldom is,
    and SemCor's which meanings are never met ("bear": to nurse, harbour).
  - A word's rare meanings filled its own Same meaning ("heel": cad, hound;
    "hold": appreciation, detention, deem): what only its own rare meanings
    have is kept out of its row - the other word, whose first meaning it
    may be, keeps it ("cad": heel). An opposite is one both ways, so it
    needs both words' entries, or neither's rare meanings alone.
  - Wiktionary pastes a thesaurus's dozens into a meaning ("animate": halt,
    stop, hold, swike): a list that long is a vote, not a word of its own.
  - Things written alike were one word: "A" (the ampere) the article "a",
    "US" "us", "He" (helium) "he"; and the grammar's own words and letters
    took another's topics ("at": oxygen - At, astatine). A symbol or a
    letter is kept apart, and the grammar's words have no topics.
  - Topics were too wide: every act for an act ("implementation": leaving,
    discovery), every verb of a verb's kind ("hold": alter, compel), every
    word of a subject ("played": side, horn) or of a field ("heel": list,
    motor - a sailor's words), another word's meaning ("dog": git, bum),
    one the word only names ("glad", a gladiolus: iris). An abstract
    kind's others, a verb's kind, a subject's other words and Wiktionary's
    fields are no topics; a word's topics are its own.
  - People's associations carry insults, stereotypes and sexual words
    ("people": stupid; "blonde": dumb; "black": slave): a bad word is in no
    other word's row; an insult is never an association; a nationality, a
    faith, a sexuality, a colour said of people, a hair colour takes none
    and gives none; a man or a woman no word for their looks; a word that
    sounds the same ("heel": heal) is none; and a word asked about takes
    what people said for it - not what they said for another ("cad": heel).
Every link goes both ways, but for what a word's own rare meanings alone
have; a word is in one row of a word only.
"""
from __future__ import annotations

import argparse
import collections
import csv
import glob
import gzip
import json
import math
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
ASSETS = ROOT / 'app' / 'assets'
HOME = Path.home()

ROWS = ['syn', 'opp', 'fam', 'topic', 'with']

# the parts of speech of the grammar's own words
CLOSED = {'pronoun', 'preposition', 'determiner', 'predeterminer', 'article',
          'conjunction', 'exclamation', 'suffix'}
# a word in two rows stays in the first of them
PRIORITY = ['opp', 'syn', 'fam', 'topic', 'with']
CAP = {'syn': 25, 'opp': 12, 'fam': 20, 'topic': 20, 'with': 30}
# a meaning's weight by its place: the commonest first
SENSE_W = [1.0, 0.8, 0.6, 0.5, 0.4, 0.35, 0.3]


def sense_w(i: int) -> float:
    return SENSE_W[i] if i < len(SENSE_W) else 0.25


def load_json(p):
    with open(p, encoding='utf-8') as f:
        return json.load(f)


# ---------------------------------------------------------------- vocabulary

class Vocab:
    def __init__(self, words):
        self.entries = {e['word']: e for e in words}
        self.order = [e['word'] for e in words]
        self.lower = {}
        for e in words:
            self.lower.setdefault(e['word'].lower(), e['word'])

    def canon(self, t: str | None) -> str | None:
        """A source's word as the vocabulary writes it, or None."""
        if not t:
            return None
        t = t.strip().strip('.').replace('_', ' ')
        if t in self.entries:
            return t
        return self.lower.get(t.lower())

    def __contains__(self, w):
        return w in self.entries


# ------------------------------------------------------------------ evidence

# 'wn', 'wikt': one of a word's first two meanings of its main part of
# speech; 'wnpos', 'wiktpos': the first of another part of speech it has;
# 'wn2', 'wikt2', 'woo2': a rarer one's; 'wnseldom', 'wiktseldom',
# 'wooseldom': one of a part of speech it seldom is (RARE_POS)
SOURCES = ['wn', 'wnpos', 'wn2', 'wnseldom', 'wnlex', 'wikt', 'wiktpos',
           'wikt2', 'wiktseldom', 'wthes', 'wentry', 'wcat', 'yandex', 'diki',
           'wooordhunt', 'woo2', 'wooseldom', 'cambridge', 'morphynet',
           'conceptnet', 'cnwikt', 'cefrj', 'swow', 'datamuse', 'dmtrg', 'dmml',
           # no source: the link is of the word's first meaning, which comes
           # first in its row
           'first']
# never in a row: rude words, whatever meaning brought them
RUDE = set('''fuck fucking shit crap crappy bitch bastard ass arse asshole cunt
dick cock prick whore slut piss pissed eff bugger bollocks wanker twat goddamn
sexy sex horny tit tits boob boobs nigger fag faggot retard whorehouse
brothel'''.split())
BIT = {s: 1 << i for i, s in enumerate(SOURCES)}
# in no other word's row, whatever brought them, though a page of their own
# keeps its rows: the List of Dirty, Naughty, Obscene and Otherwise Bad
# Words (LDNOOBW, CC BY 4.0) - read in build() - and the slurs it misses
SENSITIVE = set('''dyke dykes homo homos retard retards retarded bimbo
tranny spastic spaz wetback gook kike spic raghead towelhead faggots damn
damned dammit damnit freaking frigging friggin
'''.split())
# never what people's associations give for another word: they were
# insults ("people": stupid; "blonde": dumb, bimbo; "fat": ugly, lazy)
INSULTS = set('''stupid dumb ugly fat lazy idiot idiots moron morons gross
disgusting loser losers freak freaks psycho creep creepy smelly slob fool
fools foolish dummy imbecile cretin weirdo nerd geek ignorant obese sexist
'''.split())
# a colour said of people and what was said with it, both ways: "black" -
# slave, rap (people's associations and ConceptNet's)
PEOPLE_COLOURS = {'black', 'white', 'brown', 'yellow', 'red'}
CHARGED = set('''slave slaves slavery rap ghetto thug thugs gang gangs
gangster crime criminal criminals racist racism monkey ape apes savage
cotton'''.split())
# the words for a people, a faith, a sexuality, beside those found in
# identity_words(): people's associations of them were stereotypes
IDENTITY = set('''gay gays lesbian lesbians homosexual homosexuals bisexual
transgender queer heterosexual jew jews jewish muslim muslims islam
islamic christian christians catholic catholics protestant hindu hindus
buddhist buddhists sikh atheist atheists arab arabs asian asians african
africans european hispanic latino latina negro mormon america africa asia
europe australia oceania antarctica blonde blond blondes brunette redhead
'''.split())
# a man or a woman, and what was said of their looks: "girl" - hot
PERSONS = set('''woman women girl girls lady ladies female wife girlfriend
mother daughter sister man men boy boys male husband boyfriend guy'''.split())
OGLING = set('''hot bombshell babe babes chick chicks broad hottie hunk
stud'''.split())


class Links:
    """Votes, small: v[row][a * n + b] = [sources' bits, score]. A source
    counts once for a pair - its first, likeliest, link (meanings come
    commonest first). Tens of millions of nested tables did not fit."""

    def __init__(self, vocab, fold):
        self.v = {r: {} for r in ROWS}
        self.id = {w: i for i, w in enumerate(vocab.order)}
        self.n = len(vocab.order)
        self.fold = fold

    def add(self, row, a, b, source, weight):
        if not a or not b or a == b:
            return
        a = self.fold(a)
        b = self.fold(b)
        ia, ib = self.id.get(a), self.id.get(b)
        if ia is None or ib is None or ia == ib:
            return
        key = ia * self.n + ib
        bit = BIT[source]
        d = self.v[row].get(key)
        if d is None:
            self.v[row][key] = [bit, weight]
        elif not d[0] & bit:
            d[0] |= bit
            d[1] += weight

    def pairs(self, row, order):
        for key, (mask, score) in self.v[row].items():
            a, b = divmod(key, self.n)
            yield order[a], order[b], mask, score


SUFFIXES = sorted(set("""ness ly er or ist ment tion ation ition sion ity ful
less ous ious eous ive ative al ial ical ic ics able ible ish y ie en ize ise
ify ship hood dom ance ence ancy ency ant ent ward wards wise ling ee ary ery
ry age ure th ing ed s es let ette ism ess some like fold proof""".split()),
                  key=len, reverse=True)
PREFIXES = ('un', 'in', 'im', 'il', 'ir', 'dis', 'non', 'mis', 're', 'de',
            'over', 'under', 'out', 'pre', 'anti', 'co', 'en', 'em', 'be',
            'up', 'fore', 'inter', 'super', 'sub', 'self')


def _stems(a):
    out = {a}
    if a.endswith('e'):
        out.add(a[:-1])
    if a.endswith('y'):
        out.add(a[:-1] + 'i')
    if a.endswith('le'):
        out.add(a[:-2])
    if len(a) > 2 and a[-1] not in 'aeiouwy':
        out.add(a + a[-1])
    return out


def _suffixes(rest, depth=2):
    if not rest:
        return True
    if depth == 0:
        return False
    return any(rest.startswith(x) and _suffixes(rest[len(x):], depth - 1)
               for x in SUFFIXES)


def derived(base, word, vocab_lower):
    """[word] made from [base]: happy - happiness, unhappy, rain - rainbow."""
    base, word = base.lower(), word.lower()
    if len(base) < 3 or base == word:
        return False
    for p in ('',) + PREFIXES:
        if p and not word.startswith(p):
            continue
        w = word[len(p):]
        for st in _stems(base):
            if w.startswith(st) and _suffixes(w[len(st):]):
                return True
    # a compound of the word and another word: rain-coat, book-shop
    w = word.replace('-', '')
    if w.startswith(base) and w[len(base):] in vocab_lower and \
            len(w) - len(base) >= 3:
        return True
    return False


def family_alike(a, b, vocab_lower, loose=False):
    """One family: one made from the other. WordNet's and Cambridge's own
    pairs only need to start alike - speak, speech; deep, depth."""
    if derived(a, b, vocab_lower) or derived(b, a, vocab_lower):
        return True
    if loose:
        n = 0
        for x, y in zip(a.lower(), b.lower()):
            if x != y:
                break
            n += 1
        return n >= 3 and n >= 0.5 * min(len(a), len(b))
    return False


# --------------------------------------------------------------------- forms

def build_forms(vocab, word_full, irregular, kaikki_path, oewn_entries):
    """form -> its words: ran -> run, happier -> happy."""
    form_of = collections.defaultdict(set)

    def add(form, base):
        base = vocab.canon(base) if base not in vocab else base
        if not base or not form:
            return
        for f in re.split(r'\s*[,/;]\s*', form):
            f = f.strip()
            if f and ' ' not in f and f.lower() != base.lower():
                form_of[f.lower()].add(base)

    for w, e in word_full.items():
        if w not in vocab:
            continue
        for v in (e.get('forms') or {}).values():
            if isinstance(v, str):
                add(v, w)
            elif isinstance(v, list):
                for x in v:
                    if isinstance(x, str):
                        add(x, w)
    for base, forms in irregular.items():
        for f in forms[1:]:
            add(f, base)
    keep = {'plural', 'past', 'participle', 'third-person', 'comparative',
            'superlative', 'present'}
    with open(kaikki_path, encoding='utf-8') as f:
        for line in f:
            d = json.loads(line)
            w = d.get('word')
            if w not in vocab:
                continue
            for fm in d.get('forms', []) or []:
                tags = set(fm.get('tags', []))
                # (a suppletive one is another word, standing in for a
                # form: "able", for "can" - being able - had kept the two
                # apart in every row, the most said of all for "able")
                if tags & keep and not tags & {'alternative', 'obsolete',
                                               'archaic', 'dialectal',
                                               'rare', 'nonstandard',
                                               'suppletive'}:
                    add(fm.get('form', ''), w)
    for lemma, poses in oewn_entries.items():
        if lemma not in vocab:
            continue
        for e in poses.values():
            for fm in e.get('form', []) or []:
                add(fm, lemma)
    return form_of


# -------------------------------------------------------------------- WordNet

POS_NAME = {'n': 'noun', 'v': 'verb', 'a': 'adjective', 's': 'adjective',
            'r': 'adverb'}

# WordNet's words as it writes them: "a" and "A", "march" and "March"
WN_WORDS: set = set()

# Datamuse's "means like" for each word, lowercase - a thin Same meaning's
# filling is to be among them, and a one-sided synonym of a word that seldom
# is a part of speech it has may be (read in datamuse_links())
MEANS_LIKE: dict = {}


def means_like(a, b) -> bool:
    """Whether Datamuse's "means like" has either word for the other."""
    return b.lower() in MEANS_LIKE.get(a, ()) or \
        a.lower() in MEANS_LIKE.get(b, ())

# how often each WordNet meaning was met in SemCor's tagged text, by sense
# key - WordNet 3.1's index.sense (read in build())
SENSE_TAGS: dict = {}

# how a word is used: its parts of speech by how often (the frequency list's
# counts, the word's forms with it). "heel" is a noun 98% of the time - the
# verb, a ship heeling over, the rest - and the vocabulary's order of them
# says nothing of that. MAIN_POS[w]: those of a fifth of its uses or more;
# RARE_POS[w]: those of under 3% and under 3 million uses ("dog", to dog;
# "glad", a gladiolus) - not "book", to book, of 4.7 million
MAIN_POS: dict = {}
RARE_POS: dict = {}
# each part of speech's share of a word's uses, by the same counts
POS_SHARE: dict = {}
# the parts of speech of a word SemCor never met it in, where it met it
# twenty times or more as another, and not its main ones: no topics of
# their own (build())
UNMET: dict = {}
TAG_POS = {'NN': 'noun', 'NNS': 'noun', 'VB': 'verb', 'VBD': 'verb',
           'VBG': 'verb', 'VBN': 'verb', 'VBP': 'verb', 'VBZ': 'verb',
           'MD': 'verb', 'JJ': 'adjective', 'JJR': 'adjective',
           'JJS': 'adjective', 'RB': 'adverb', 'RBR': 'adverb',
           'RBS': 'adverb', 'RP': 'adverb', 'WRB': 'adverb',
           'DT': 'determiner', 'WDT': 'determiner', 'PDT': 'predeterminer',
           'IN': 'preposition', 'TO': 'preposition', 'PRP': 'pronoun',
           'PRP$': 'pronoun', 'WP': 'pronoun', 'WP$': 'pronoun',
           'EX': 'pronoun', 'CC': 'conjunction', 'UH': 'exclamation'}
# a numeral counts as the noun and the adjective it is to WordNet: "six"
# was a rare noun and a rare adjective, and lost five, seven, eight
NUMERAL = ('noun', 'adjective', 'number')
OPEN_POS = {'noun', 'verb', 'adjective', 'adverb'}


def pos_use(vocab, freq_path):
    """MAIN_POS and RARE_POS, from data/word_pos.csv beside the list."""
    here = Path(freq_path).parent
    words = {}
    with open(freq_path, encoding='utf-8') as f:
        for r in csv.DictReader(f):
            words[r['word_id']] = r['word']
    with open(here / 'pos_tags.csv', encoding='utf-8') as f:
        tags = {r['tag_id']: r['tag'] for r in csv.DictReader(f)}
    counts = collections.defaultdict(collections.Counter)
    with open(here / 'word_pos.csv', encoding='utf-8') as f:
        for r in csv.DictReader(f):
            tag = tags.get(r['pos_tag_id'])
            kinds = NUMERAL if tag == 'CD' else (TAG_POS.get(tag),)
            # a form that is a word of the vocabulary counts for itself:
            # "running" was counted as "run", and its adjective as none
            w = vocab.canon(words.get(r['word_id']))
            if not w:
                w = vocab.canon(words.get(r['lemma_word_id']))
            for kind in kinds:
                if kind and w:
                    counts[w][kind] += int(r['frequency_count'] or 0)
    for w in vocab.order:
        own = vocab.entries[w].get('pos') or []
        c = counts.get(w)
        total = sum(c[p] for p in own) if c else 0
        if total < 200_000:
            continue  # too seldom met to tell
        POS_SHARE[w] = {p: c[p] / total for p in own}
        MAIN_POS[w] = {p for p in own if c[p] >= 0.2 * total} or {own[0]}
        RARE_POS[w] = {p for p in own if p in OPEN_POS and
                       c[p] < 0.03 * total and c[p] < 3_000_000}


def is_main(w, p, own) -> bool:
    """Whether [p] is one of [w]'s main parts of speech - without counts,
    the vocabulary's first."""
    m = MAIN_POS.get(w)
    return p in m if m is not None else bool(own) and p == own[0]


def is_rare(w, p) -> bool:
    return p in RARE_POS.get(w, ())

# WordNet's kinds of things whose hundreds of others are no topic: every act
# is a kind of "act", every state of "state"
ABSTRACT = {'noun.act', 'noun.state', 'noun.attribute', 'noun.communication',
            'noun.cognition', 'noun.event', 'noun.process', 'noun.relation',
            'noun.time', 'noun.quantity', 'noun.phenomenon', 'noun.possession',
            'noun.Tops', 'noun.motive', 'noun.group', 'noun.feeling'}

# the vocabulary's parts of speech as WordNet has them: "all", "no" are its
# adjectives, "on", "off", "as" (as tall as) its adverbs
WN_KIND = {'determiner': {'adjective'}, 'predeterminer': {'adjective'},
           'number': {'adjective', 'noun'}, 'preposition': {'adverb'},
           'conjunction': {'adverb'}}


def written_alike(t, c) -> bool:
    """Is [t], as a source writes it, another word than the vocabulary's [c],
    only written alike: "A", the ampere, for "a"; "US" for "us"; "March"
    for "march" (WordNet has a "march" of its own) - but "London" is the
    vocabulary's "london"."""
    t = t.strip().strip('.').replace('_', ' ')
    return c != t and t != t.lower() and (t.isupper() or t.lower() in WN_WORDS)


class WordNet:
    def __init__(self, folder):
        self.entries = {}
        for p in sorted(glob.glob(os.path.join(folder, 'entries-*.json'))):
            self.entries.update(load_json(p))
        self.synsets = {}
        self.lexfile = {}
        for p in sorted(glob.glob(os.path.join(folder, '*.json'))):
            name = os.path.basename(p)
            if name.startswith('entries') or name == 'frames.json':
                continue
            d = load_json(p)
            lex = name[:-5]
            for sid, s in d.items():
                for k in ('definition', 'example', 'ili', 'wikidata',
                          'source', 'exemplifies'):
                    s.pop(k, None)
                self.synsets[sid] = s
                self.lexfile[sid] = lex
        self.sense_lemma = {}
        self.sense_synset = {}
        self.rank_in = {}  # (lemma, synset) -> its place among the lemma's
        for lemma, poses in self.entries.items():
            for e in poses.values():
                for i, s in enumerate(e.get('sense', [])):
                    self.sense_lemma[s['id']] = lemma
                    self.sense_synset[s['id']] = s['synset']
                    self.rank_in.setdefault((lemma, s['synset']), i)
        self.hyponyms = collections.defaultdict(list)
        self.holonyms = collections.defaultdict(list)
        self.attribute_of = collections.defaultdict(list)  # adj synset -> nouns
        for sid, s in self.synsets.items():
            for h in s.get('hypernym', []):
                self.hyponyms[h].append(sid)
            for k in ('mero_part', 'mero_member', 'mero_substance'):
                for m in s.get(k, []):
                    self.holonyms[m].append(sid)
            for a in s.get('attribute', []):
                self.attribute_of[a].append(sid)
                self.attribute_of[sid].append(a)
        self.lemma_pos = {l: set(p.keys()) for l, p in self.entries.items()}

    def senses(self, lemma):
        """[(pos letter, place, sense)] of a word, commonest meanings first."""
        out = []
        for pos, e in self.entries.get(lemma, {}).items():
            for i, s in enumerate(e.get('sense', [])):
                out.append((pos, i, s))
        return out

    def members(self, sid):
        return self.synsets.get(sid, {}).get('members', [])


def wordnet_links(links, vocab, wn, freq_rank):
    adj_nouns_by_lex = collections.defaultdict(set)   # noun lexfile -> adjs
    adj_lex = collections.defaultdict(set)             # adj -> noun lexfiles
    for w in vocab.order:
        for pos, i, s in wn.senses(w):
            if pos not in 'as' or i > 2:
                continue
            nouns = []
            for d in s.get('derivation', []):
                sid = wn.sense_synset.get(d)
                if sid and sid.endswith('-n'):
                    nouns.append(sid)
            nouns += [a for a in wn.attribute_of.get(s['synset'], [])
                      if a.endswith('-n')]
            for n in nouns:
                lex = wn.lexfile.get(n, '')
                if lex in ('noun.feeling', 'noun.state', 'noun.attribute',
                           'noun.body', 'noun.cognition'):
                    adj_nouns_by_lex[lex].add(w)
                    adj_lex[w].add(lex)

    def cv(t, sid=None):
        """A member of the meaning [sid] as the vocabulary writes it - not
        another word written alike ("A", the ampere, is no "a"), nor one of
        another part of speech here: "or" is no noun, an operating room, as
        "in" is none, an inch."""
        c = vocab.canon(t)
        if c is None or sid is None:
            return c
        if written_alike(t, c):
            return None
        own = vocab.entries[c].get('pos') or []
        kinds = set(own).union(*(WN_KIND.get(p, set()) for p in own))
        if own and POS_NAME.get(sid[-1]) not in kinds:
            return None
        return c

    def member_w(m, sid):
        """A member for whom this meaning is a rare one counts for less:
        lettuce, cabbage are slang for money in WordNet."""
        r = wn.rank_in.get((m, sid), 0)
        return 1.0 if r < 2 else 0.35

    for w in vocab.order:
        senses = wn.senses(w)
        if not senses:
            continue
        own = vocab.entries[w].get('pos') or []
        # how often each meaning was met in text (SemCor's tags, WordNet
        # 3.1): a meaning never met where its part of speech was met twenty
        # times or more is a rare one, whatever its place (under a tenth of
        # them took good ones too: "first" - "second", "whole" - "half")
        tags = collections.Counter()
        for p_, _, s_ in senses:
            tags[POS_NAME.get(p_)] += SENSE_TAGS.get(s_['id']) or 0
        for pos, i, s in senses:
            if own and POS_NAME.get(pos) not in own:
                continue  # "small" is no noun here: the small of the back
            if i >= 6:
                # a rare meaning's, as rare: "hold" is "adjudge" in its
                # eighth, and was "adjudge"'s - that one's first - alone
                for m in wn.synsets.get(s['synset'], {}).get('members', []):
                    links.add('syn', w, cv(m, s['synset']), 'wn2', 0.1)
                continue
            main = is_main(w, POS_NAME.get(pos), own)
            rare = is_rare(w, POS_NAME.get(pos))
            # (an opposite keeps its meaning's own place: WordNet has "first"
            # - "second" only in meanings never met)
            opp_src = ('wn' if i < 2 and main else 'wnseldom' if rare else
                       'wnpos' if i == 0 else 'wn2')
            if tags[POS_NAME.get(pos)] >= 20 and not SENSE_TAGS.get(s['id']):
                main, i = False, max(i, 2)  # never met: not its own
            sw = sense_w(i) * (1.0 if main else 0.7)
            # a first meaning of its main part of speech is WordNet's word;
            # any other only with another's ("cold": partly, awake), and a
            # rare part of speech's is a rare meaning ("heel", to list)
            src = ('wn' if i < 2 and main else 'wnseldom' if rare else
                   'wnpos' if i == 0 else 'wn2')
            first = i == 0 and main
            sid = s['synset']
            syn = wn.synsets.get(sid, {})

            def say(row, c, weight):
                links.add(row, w, c, opp_src if row == 'opp' else src, weight)
                if first:
                    links.add(row, w, c, 'first', 0)

            # what the meaning is to the other word, its own side says
            for m in syn.get('members', []):
                say('syn', cv(m, sid), 3 * sw * member_w(m, sid))
            for sim in syn.get('similar', []):
                for m in wn.members(sim):
                    say('syn', cv(m, sim), 1.5 * sw * member_w(m, sim))
            for a in s.get('antonym', []):
                say('opp', cv(wn.sense_lemma.get(a), wn.sense_synset.get(a)),
                    3 * sw)
            # a satellite's opposites are its head's: glad - sad
            if pos == 's':
                for sim in syn.get('similar', []):
                    for m in wn.members(sim):
                        for _, _, hs in wn.senses(m):
                            if hs['synset'] == sim:
                                for a in hs.get('antonym', []):
                                    say('opp', cv(wn.sense_lemma.get(a),
                                                  wn.sense_synset.get(a)),
                                        1.5 * sw)
            for k in ('derivation', 'pertainym', 'participle'):
                for d in s.get(k, []):
                    links.add('fam', w, cv(wn.sense_lemma.get(d)), 'wn',
                              3 * sw)
            for k in ('agent', 'event', 'result', 'instrument', 'undergoer',
                      'state', 'property', 'location', 'uses', 'by_means_of',
                      'vehicle', 'material', 'body_part', 'destination'):
                for d in s.get(k, []):
                    links.add('fam', w, cv(wn.sense_lemma.get(d)), 'wn',
                              2 * sw)
            if i > 1 or pos in 'asr' or rare or \
                    POS_NAME.get(pos) in UNMET.get(w, ()):
                continue  # an adjective has no kinds; its subjects were noise
            if not main:
                sw *= 0.5  # "quick", the flesh under a nail: not its topic
            members = syn.get('members', [])
            if w in members[2:]:
                # a meaning it is only another name of: "glad", the third
                # of gladiolus, gladiola, glad, sword lily - not an iris
                sw *= 0.25
            if i == 1:
                # a second meaning's topics only with another source's: a
                # heel is the foot's (Wiktionary too), a dog no dull woman's
                # - git, bum, snob
                sw *= 0.25
            # the kind of thing it is, the others of that kind, its kinds - a
            # verb's only its kinds, the ways of doing it ("walk": stroll,
            # march): its own kind is "change", "make", "cause", and the
            # others of those anything ("hold": alter, compel) - and even a
            # kind of a dozen others was half another's (smile: mop; spend:
            # abuse)
            for h in syn.get('hypernym', []) if pos != 'v' else []:
                if wn.lexfile.get(h) == 'noun.Tops':
                    continue  # "implementation": an act; "teacher": an abstraction
                for m in wn.members(h):
                    links.add('topic', w, cv(m, h), 'wn',
                              2.5 * sw * member_w(m, h))
                sibs = [x for x in wn.hyponyms.get(h, []) if x != sid]
                wide = len(sibs) > 60
                if len(sibs) > 20 and wn.lexfile.get(h) in ABSTRACT:
                    # an abstract kind's dozens of others: "exclamation",
                    # every utterance - pronunciation, profanity, hem
                    sibs = []
                if wide:
                    # a kind with hundreds of others: its commonest
                    sibs = sorted(sibs, key=lambda x: min(
                        [freq_rank.get(cv(m), 10**9) for m in wn.members(x)]
                        or [10**9]))[:40]
                for x in sibs:
                    for m in wn.members(x):
                        links.add('topic', w, cv(m, x), 'wn',
                                  (1.0 if wide else 2.0) * sw * member_w(m, x))
            ways = wn.hyponyms.get(sid, [])
            if pos == 'v' and len(ways) > 30:
                ways = []  # "cause": hold, compel, induce, stimulate...
            for x in ways[:30]:
                for m in wn.members(x):
                    links.add('topic', w, cv(m, x), 'wn',
                              1.5 * sw * member_w(m, x))
            # its parts and what it is a part of - a second meaning's too, as
            # a heel is of the foot (a ship's parts: its hold, rarely what
            # "hold" is)
            pw = 2.0 if i == 1 else 1.0
            for k in ('mero_part', 'mero_member', 'mero_substance'):
                for x in syn.get(k, []):
                    for m in wn.members(x):
                        links.add('topic', w, cv(m, x), 'wn',
                                  1.5 * pw * sw * member_w(m, x))
            for x in wn.holonyms.get(sid, []):
                for m in wn.members(x):
                    links.add('topic', w, cv(m, x), 'wn',
                              1.5 * pw * sw * member_w(m, x))
            for k in ('entails', 'causes'):
                for x in syn.get(k, []):
                    for m in wn.members(x):
                        links.add('topic', w, cv(m, x), 'wn',
                                  1.5 * sw * member_w(m, x))
            # its subject ("played": game) - not the subject's other words,
            # "played" for "side" and "horn"
            for d in syn.get('domain_topic', []):
                for m in wn.members(d):
                    links.add('topic', w, cv(m, d), 'wn',
                              1.5 * sw * member_w(m, d))


# ------------------------------------------------- Wiktionary's topic groups

CAT_NOISE = re.compile(
    r"English|Terms|terms|Pages|Entries|entries|words|links|Requests|requests|"
    r"translation|Sign Language|with |Rhymes|pronunciation|Quotation|"
    r"quotation|etymolog|Middle |Old |language|Language|spellings|forms|"
    r"Kenyan|Australian|American|British|Canadian|Irish|Scottish|Indian|"
    r"New Zealand|South African|Philippine|Singapore|Hong Kong|Jamaican|"
    r"Nigerian|Malaysian|abbreviations|acronyms|initialisms|derived|"
    r"suffixed|prefixed|compounded|redlinks|Transliteration|transliteration|"
    r"Lemmas|lemmas|Undefined|Pejoratives|Slang|Vulgarities|Offensive|"
    r"Ethnic slurs|Swear|Collective nouns|Calculator|calculator|Homophones|"
    r"Heteronyms|Contranyms|palindromes|Palindromes|Uncountable|uncountable|"
    r"Countable|Plurale|nouns|verbs|adjectives|adverbs")


def wikt_topics_cache(gz_path, cache_path, vocab):
    """Wiktionary's topic groups of each meaning - Emotions, Furniture,
    Temperature, Gaits - once, from the full dump (the app's extract has
    none)."""
    if os.path.exists(cache_path) and \
            os.path.getmtime(cache_path) > os.path.getmtime(gz_path):
        return
    tmp = cache_path + '.tmp'
    # a meaning's place among the word's meanings of its part of speech, in
    # all its entries: a second history's first is not the word's first
    # ("big", barley, after the size)
    before = collections.Counter()
    with gzip.open(gz_path, 'rt', encoding='utf-8') as f, \
            open(tmp, 'w', encoding='utf-8') as out:
        for line in f:
            d = json.loads(line)
            word = d.get('word')
            if word not in vocab or d.get('lang_code') != 'en':
                continue
            start = before[(word, d.get('pos'))]
            before[(word, d.get('pos'))] += len(d.get('senses', []))
            for i, s in enumerate(d.get('senses', [])[:4], start):
                for c in s.get('categories', []) or []:
                    name = c.get('name', '') if isinstance(c, dict) else ''
                    if name and len(name) <= 40 and not CAT_NOISE.search(name):
                        out.write(f"{word}\t{d.get('pos')}\t{i}\t{name}\n")
    os.replace(tmp, cache_path)


# Wiktionary's fields - what a meaning is used in, not a set of things: in
# "Nautical" is every word with a sailor's meaning ("heel", "list", "motor"),
# in "Electronics" every one with an engineer's ("implementation", "via",
# "receiver")
FIELDS = re.compile(
    r"^(Nautical|Electronics|Electricity|Physics|Chemistry|Computing|"
    r"Programming|Software|Internet|Networking|Telecommunications|Law|Legal.*|"
    r"Medicine|Pathology|Surgery|Pharmacology|Military|Mathematics|Statistics|"
    r"Music|Grammar|Linguistics|Rhetoric|Biology|Botany|Zoology|Genetics|"
    r"Christianity|Religion|Theology|Politics|Government|Finance|Banking|"
    r"Business|Economics|Accounting|Insurance|Trading|Architecture|Acoustics|"
    r"Optics|Mechanics|Aviation|Engineering|Geology|Astronomy|Philosophy|"
    r"Logic|Psychology|Sociology|Printing|Photography|Heraldry|Cricket|Golf|"
    r"Baseball|Card games|Chess|Gambling|Firearms|Hunting|Fishing|Journalism|"
    r"Advertising|Marketing|Management|Education|Science|Sciences|Technology|"
    r"Cryptography|Video games|People|Collectives)$")
# and groups of no subject: a number's - every word with the idea of one in
# it ("first", "only": united, unilateral, autocracy, monochrome, loner) -
# a sex's ("king": fisherman, Frenchman, widower; stud, colt), a story's
# types ("professor": idiot, housewife, magician)
NO_SUBJECT = re.compile(
    r"^(Zero|One|Two|Three|Four|Five|Six|Seven|Eight|Nine|Ten|Eleven|Twelve|"
    r"Twenty|Hundred|Thousand|Male people|Female people|Male animals|"
    r"Female animals|Stock characters)$")


def wikt_topic_links(links, vocab, cache_path, freq_rank):
    pos_map = {'adj': 'adjective', 'adv': 'adverb', 'noun': 'noun',
               'verb': 'verb'}
    members = collections.defaultdict(set)
    with open(cache_path, encoding='utf-8') as f:
        for line in f:
            w, pos, i, name = line.rstrip('\n').split('\t')
            if w not in vocab:
                continue  # a word taken out since the cache was made
            own = vocab.entries[w].get('pos') or []
            if int(i) > 0 or (own and pos_map.get(pos) not in own) or \
                    FIELDS.match(name) or NO_SUBJECT.match(name) or \
                    is_rare(w, pos_map.get(pos)) or \
                    pos_map.get(pos) in UNMET.get(w, ()):
                continue
            members[name].add(w)

    def linked(a, b):
        ia, ib = links.id.get(links.fold(a)), links.id.get(links.fold(b))
        if ia is None or ib is None:
            return False
        return any(ia * links.n + ib in links.v[r] or
                   ib * links.n + ia in links.v[r] for r in ROWS)
    for name, ws in members.items():
        n = len(ws)
        weight = 1.6 if n <= 60 else 0.4
        if weight > 1:
            # a group's own words: a common one the other sources link to a
            # tenth of its others at least - "fig", of Fruits: melon, plum -
            # not a word in it for a meaning aside, given all of them
            # ("complain", in Sounds: boom, crash; "last", a shoemaker's, in
            # Tools: saw, drill; "late", the dead, in Death; "watch" in
            # Sleep); a rarer one, which they say less of, to one ("lope",
            # of Gaits: trot - not "panther", of Mythological creatures)
            def need(a):
                return max(2, 0.1 * (n - 1)) \
                    if freq_rank.get(a, 10**9) < 10000 else 1
            own = {a for a in ws
                   if sum(linked(a, b) for b in ws if b != a) >= need(a)}
            if CATS_LOG is not None:
                CATS_LOG.extend((name, n, a) for a in sorted(ws - own))
            ws = own
        common = sorted(ws, key=lambda x: freq_rank.get(x, 10**9))[:60]
        for a in ws:
            for b in common:
                links.add('topic', a, b, 'wcat', weight)


# ----------------------------------------------------------------- Wiktionary

BAD_TAGS = {'vulgar', 'offensive', 'derogatory', 'slang', 'obsolete',
            'archaic', 'rare', 'dated', 'dialectal', 'ethnic', 'slur',
            'pejorative', 'euphemistic', 'nonstandard', 'humorous',
            'Internet', 'jocular'}


def kaikki_links(links, vocab, path):
    pos_map = {'adj': 'adjective', 'adv': 'adverb', 'noun': 'noun',
               'verb': 'verb'}

    def words(xs):
        for x in xs or []:
            t = x.get('word') if isinstance(x, dict) else None
            if t and ' ' not in t.strip() and \
                    not set(x.get('tags', []) or []) & BAD_TAGS:
                c = vocab.canon(t)
                if c and not written_alike(t, c):  # "US", America's: no "us"
                    yield c, x
    # the meanings of a word's entries before this one, of its part of
    # speech: a second history's first meaning is not the word's
    before = collections.Counter()
    with open(path, encoding='utf-8') as f:
        for line in f:
            d = json.loads(line)
            w = vocab.canon(d.get('word'))
            if not w or d.get('word') != w and d.get('word', '').lower() != w.lower():
                continue
            if written_alike(d['word'], w):
                continue  # "A", the ampere, a grade: not the "a" here
            own = vocab.entries[w].get('pos') or []
            if own and pos_map.get(d.get('pos')) not in own:
                continue
            main = is_main(w, pos_map.get(d.get('pos')), own)
            rare = is_rare(w, pos_map.get(d.get('pos')))
            pw = 1.0 if main else 0.7
            # (no topics of a part of speech SemCor never met it in)
            topics = pos_map.get(d.get('pos')) not in UNMET.get(w, ())
            kept = [s for s in d.get('senses', [])
                    if not set(s.get('tags', []) or []) & BAD_TAGS]
            start = before[(w, d.get('pos'))]
            before[(w, d.get('pos'))] += len(kept)
            for i, s in enumerate(kept[:6], start):
                sw = sense_w(i) * pw
                src = ('wikt' if i < 2 and main else 'wiktseldom' if rare
                       else 'wiktpos' if i == 0 else 'wikt2')
                for row, k in (('syn', 'synonyms'), ('opp', 'antonyms')):
                    xs = s.get(k) or []
                    # dozens: a thesaurus page's, pasted in - "animate", to
                    # set moving: halt, stop, hold, swike
                    many = len(xs) > 10
                    for c, _ in words(xs):
                        links.add(row, w, c, 'wthes' if many else src,
                                  (0.7 if many else 2) * sw)
                        if i == 0 and main and not many:
                            links.add(row, w, c, 'first', 0)
                if not topics:
                    continue
                for c, _ in words(s.get('coordinate_terms')):
                    links.add('topic', w, c, 'wikt', 1.5 * sw)
                for c, _ in words(s.get('hypernyms')):
                    links.add('topic', w, c, 'wikt', 1.5 * sw)
                for c, _ in words(s.get('hyponyms')):
                    links.add('topic', w, c, 'wikt', 1.0 * sw)
            for c, x in words(d.get('synonyms')):
                # a whole thesaurus page: a vote, not a word on its own
                links.add('syn', w, c, 'wthes', 0.7 * pw)
            for c, _ in words(d.get('antonyms')):
                # of no meaning in particular: a vote, not a rare meaning's
                links.add('opp', w, c, 'wentry', 1.5 * pw)
            for c, _ in words(d.get('derived')):
                links.add('fam', w, c, 'wikt', 1.5 * pw)
            for c, _ in words(d.get('related')):
                # "related terms" are any of a word's history: doctrine
                links.add('fam', w, c, 'wikt2', 1.0 * pw)
            if not topics:
                continue
            for k in ('hypernyms', 'coordinate_terms'):
                for c, _ in words(d.get(k)):
                    links.add('topic', w, c, 'wikt', 1.2 * pw)
            for k in ('hyponyms', 'meronyms', 'holonyms'):
                for c, _ in words(d.get(k)):
                    links.add('topic', w, c, 'wikt', 0.9 * pw)


def word_full_links(links, vocab, word_full):
    for w, e in word_full.items():
        w = vocab.canon(w)
        if not w:
            continue
        for i, s in enumerate(e.get('senses', [])[:6]):
            for t in s.get('synonyms', []) or []:
                c = vocab.canon(t) if isinstance(t, str) and ' ' not in t else None
                if c and written_alike(t, c):
                    continue
                links.add('syn', w, c, 'wikt' if i < 2 else 'wikt2',
                          2 * sense_w(i))
                if i == 0:
                    links.add('syn', w, c, 'first', 0)


# --------------------------------------------------------- app's dictionaries

def shards(name):
    for p in sorted(glob.glob(str(ASSETS / name / '*.json'))):
        yield from load_json(p).items()


def dictionary_links(links, vocab):
    def cv(t):
        c = vocab.canon(t)
        return None if c and written_alike(t, c) else c

    for w, blocks in shards('yadictionary'):
        w = vocab.canon(w)
        if not w:
            continue
        for b in blocks:
            for r in b.get('related', []) or []:
                row = {'Синонимы': 'syn', 'Антонимы': 'opp',
                       'Родственные слова': 'fam'}.get(r.get('type'))
                for t in r.get('words', []) or []:
                    if row and isinstance(t, str) and ' ' not in t:
                        links.add(row, w, cv(t), 'yandex', 1.0)
    for w, blocks in shards('diki'):
        w = vocab.canon(w)
        if not w:
            continue
        stack = list(blocks)
        while stack:
            o = stack.pop()
            if isinstance(o, list):
                stack.extend(o)
            elif isinstance(o, dict):
                if 'references' in o:
                    for r in o.get('references') or []:
                        row = {'synonim': 'syn', 'synonimy': 'syn',
                               'przeciwieństwo': 'opp',
                               'przeciwieństwa': 'opp'}.get(r.get('type'))
                        for x in r.get('words', []) or []:
                            t = x.get('word') if isinstance(x, dict) else x
                            if row and isinstance(t, str) and ' ' not in t:
                                links.add(row, w, cv(t), 'diki', 1.0)
                for v in o.values():
                    if isinstance(v, (list, dict)):
                        stack.append(v)
    for w, blocks in shards('wooordhunt'):
        w = vocab.canon(w)
        if not w:
            continue
        for b in blocks:
            for r in (b.get('russian') or {}).get('relatedWords', []) or []:
                t = r.get('word')
                if isinstance(t, str) and ' ' not in t:
                    links.add('fam', w, cv(t), 'wooordhunt', 0.7)
            own = vocab.entries[w].get('pos') or []
            for p in (b.get('english') or {}).get('partsOfSpeech', []) or []:
                main = not own or is_main(w, p.get('pos'), own)
                seldom = is_rare(w, p.get('pos'))
                common = 2 if main else 1
                for i, m in enumerate(p.get('meanings', []) or []):
                    for t in m.get('synonyms', []) or []:
                        if isinstance(t, str) and ' ' not in t:
                            links.add('syn', w, cv(t), 'wooseldom' if seldom
                                      else 'wooordhunt' if i < common
                                      else 'woo2', 1.0 * sense_w(i))
                            if main and i == 0:
                                links.add('syn', w, cv(t), 'first', 0)
    for w, blocks in shards('cambridge'):
        w = vocab.canon(w)
        if not w:
            continue
        for b in blocks:
            for en in b.get('entries', []) or []:
                for df in en.get('derivedForms', []) or []:
                    t = df.get('word') if isinstance(df, dict) else None
                    if t and ' ' not in t:
                        links.add('fam', w, cv(t), 'cambridge', 2.0)
                refs = list(en.get('crossReferences', []) or [])
                for s in en.get('senses', []) or []:
                    refs += s.get('crossReferences', []) or []
                for r in refs:
                    kind = (r.get('type') or '').lower()
                    for t in r.get('words', []) or []:
                        t = t.get('word') if isinstance(t, dict) else t
                        if not isinstance(t, str) or ' ' in t:
                            continue
                        if kind.startswith('related word'):
                            links.add('fam', w, cv(t), 'cambridge',
                                      1.0)
                        elif kind in ('see also', 'compare', 'see'):
                            links.add('topic', w, cv(t), 'cambridge',
                                      0.7)


# ------------------------------------------------------------------ MorphyNet

MN_POS = {'N': 'noun', 'V': 'verb', 'J': 'adjective', 'R': 'adverb'}


def morphynet_links(links, vocab, path):
    """Its pairs whose parts of speech the vocabulary agrees with: it has
    apple - apply, an adjective in -y; "apply" is a verb."""
    lower = {w.lower() for w in vocab.order}
    with open(path, encoding='utf-8') as f:
        for row in csv.reader(f, delimiter='\t'):
            if len(row) < 6:
                continue
            a, b = vocab.canon(row[0]), vocab.canon(row[1])
            if not a or not b or a == b:
                continue
            pa = vocab.entries[a].get('pos') or []
            pb = vocab.entries[b].get('pos') or []
            if MN_POS.get(row[2]) not in pa or MN_POS.get(row[3]) not in pb:
                continue
            if derived(a, b, lower):
                links.add('fam', a, b, 'morphynet', 2.0)


# ----------------------------------------------------------------- ConceptNet

CN_WITH = {'RelatedTo', 'AtLocation', 'UsedFor', 'CapableOf', 'HasProperty',
           'Causes', 'HasSubevent', 'HasFirstSubevent', 'HasLastSubevent',
           'HasPrerequisite', 'Desires', 'MotivatedByGoal', 'ReceivesAction',
           'CreatedBy', 'LocatedNear', 'CausesDesire', 'SymbolOf',
           'ObstructedBy', 'MadeOf', 'HasA', 'PartOf'}
CN_TOPIC = {'IsA'}
CN_FORMS = {'FormOf'}
# the datasets of what people know of things; not names (DBpedia), other
# languages' dictionaries, or emoji
CN_KEEP = ('/d/conceptnet/4/en', '/d/verbosity', '/d/wiktionary/en',
           '/d/wordnet/3.1')


def conceptnet_cache(gz_path, cache_path, vocab):
    """The English edges between two of the vocabulary's words, once."""
    if os.path.exists(cache_path) and \
            os.path.getmtime(cache_path) > os.path.getmtime(gz_path):
        return
    n = kept = 0
    tmp = cache_path + '.tmp'
    with gzip.open(gz_path, 'rt', encoding='utf-8') as f, \
            open(tmp, 'w', encoding='utf-8') as out:
        for line in f:
            n += 1
            parts = line.rstrip('\n').split('\t')
            if len(parts) < 5:
                continue
            rel, start, end = parts[1][3:], parts[2], parts[3]
            if not (start.startswith('/c/en/') and end.startswith('/c/en/')):
                continue
            if rel not in CN_WITH | CN_TOPIC | CN_FORMS | {'Synonym',
                                                           'Antonym'}:
                continue
            a = vocab.canon(start.split('/')[3])
            b = vocab.canon(end.split('/')[3])
            if not a or not b or a == b:
                continue
            meta = json.loads(parts[4])
            ds = meta.get('dataset', '')
            if not ds.startswith(CN_KEEP):
                continue
            out.write(f"{rel}\t{a}\t{b}\t{meta.get('weight', 1.0)}\t{ds}\n")
            kept += 1
    os.replace(tmp, cache_path)
    print(f'ConceptNet: {n:,} edges read, {kept:,} kept', file=sys.stderr)


def conceptnet_links(links, form_of, cache_path):
    with open(cache_path, encoding='utf-8') as f:
        for line in f:
            rel, a, b, w, ds = line.rstrip('\n').split('\t')
            w = float(w)
            if rel in CN_FORMS:
                form_of[a.lower()].add(b)
            elif rel in CN_TOPIC:
                # WordNet's kinds again, of no meaning in particular ("music":
                # a punishment, "teacher": an abstraction) - WordNet's own
                # are here; the crowd's a vote ("cold": an adjective)
                if ds.startswith('/d/wordnet'):
                    continue
                links.add('topic', a, b, 'conceptnet', 0.4 * min(1.5, w))
            elif rel in CN_WITH:
                # crowd-sourced facts; Wiktionary's "related" is any link
                strong = ds.startswith(('/d/conceptnet/4/en', '/d/verbosity'))
                links.add('with', a, b,
                          'conceptnet' if strong else 'cnwikt',
                          min(3.0, w) * (1.0 if strong else 0.4))


# -------------------------------------------------------------------- CEFR-J

# ------------------------------------------------------- Small World of Words

def identity_words(vocab, wn, topics_path):
    """The words for a people, a faith, a sexuality, of which people's
    associations were stereotypes ("blonde": dumb), as were some for them:
    those written only with a capital in WordNet that are an adjective or a
    person or a group ("American", "Australian" - not "Monday"), the
    countries Wiktionary groups, the continents, and IDENTITY."""
    out = set(IDENTITY)
    kinds = {'noun.person', 'noun.group'}
    for w in vocab.order:
        cap = w[:1].upper() + w[1:].lower()
        if w.lower() in wn.entries or cap not in wn.entries:
            continue
        for pos, e in wn.entries[cap].items():
            if pos in 'as' or any(wn.lexfile.get(s['synset']) in kinds
                                  for s in e.get('sense', [])):
                out.add(w.lower())
                break
    if os.path.exists(topics_path):
        with open(topics_path, encoding='utf-8') as f:
            for line in f:
                w, pos, i, name = line.rstrip('\n').split('\t')
                if re.match(r'^(Nationalities|Demonyms|Countries in .*)$',
                            name):
                    out.add(w.lower())
    return out


def swow_links(links, vocab, path, identity=frozenset(), ipa=None):
    """What people say first when they hear a word - the Small World of
    Words English norms (SWOW-EN18, De Deyne et al. 2019), used with the
    project's permission: each cue's answers from about 300 people, kept
    when two or more gave the same one ("erosion": water, wind,
    weathering - not "worm", one person's). Goes with, the stronger
    first."""
    ipa = ipa or {}
    cues = set()

    def sounds(w):
        x = ipa.get(w) or {}
        return {v for v in (x.get('uk'), x.get('us')) if v}

    with open(path, encoding='utf-8') as f:
        next(f)
        for line in f:
            cue, answer, count, total, strength = line.rstrip('\n').split('\t')
            c = vocab.canon(cue)
            if c and not written_alike(cue, c):
                cues.add(c)
            if int(count) < 2 or ' ' in answer:
                continue
            a, b = vocab.canon(cue), vocab.canon(answer)
            if not a or not b or written_alike(cue, a) or \
                    written_alike(answer, b):
                continue
            al, bl = a.lower(), b.lower()
            if al in INSULTS or bl in INSULTS or al in identity or \
                    bl in identity or al in SENSITIVE or bl in SENSITIVE:
                continue  # (both ways: for "stupid" people said "people")
            if sounds(a) & sounds(b):
                continue  # a word that sounds the same: "heel" - heal
            if al in PERSONS and bl in OGLING or bl in PERSONS and al in OGLING:
                continue
            links.add('with', a, b, 'swow', 1.0 + 20 * float(strength))
    return cues


# ------------------------------------------------------------------ Datamuse

def datamuse_links(links, vocab, path):
    """The Datamuse API's related words, harvested once with Datamuse's
    permission (harvest_datamuse.py): the adjectives said of a noun and the
    nouns an adjective is said of, from Google Books ("decision": informed,
    hasty; "beach": sandy, pebble) - Goes with, the first twenty enough on
    their own; and the words met with it in the same text - a vote. Not a
    word given for hundreds of others - "little", "old", "big" for any
    noun, "manner", "way" for any adjective, "you" met with anything - and
    not its "means like": as often a cousin as a synonym (bull: calf).
    The adjectives of a word mostly a noun, the nouns of one mostly an
    adjective, and each an adjective or a noun: Google Books' "able bind",
    "able harness", "able hereafter" were "able to bind" with its "to"
    lost, and gave "able" bind, harness, hereafter, fake."""
    common = {'rel_jjb': 300, 'rel_jja': 200, 'rel_trg': 150}
    pair_pos = {'rel_jjb': ('noun', 'adjective'),
                'rel_jja': ('adjective', 'noun')}

    def mainly(x, p):
        return p in (MAIN_POS.get(x) or
                     set((vocab.entries[x].get('pos') or [])[:1]))
    given = collections.defaultdict(collections.Counter)
    with open(path, encoding='utf-8') as f:
        for line in f:
            d = json.loads(line)
            if d['rel'] in common:
                for x in d['found']:
                    given[d['rel']][x.get('word', '')] += 1
    with open(path, encoding='utf-8') as f:
        for line in f:
            d = json.loads(line)
            rel = d['rel']
            w = vocab.canon(d['word'])
            if w and rel == 'ml':
                MEANS_LIKE[w] = {x.get('word', '').lower() for x in d['found']}
            if not w or rel not in common:
                continue
            if rel in pair_pos and not mainly(w, pair_pos[rel][0]):
                continue
            for place, x in enumerate(d['found']):
                t = x.get('word', '')
                if ' ' in t or given[rel][t] > common[rel]:
                    continue
                c = vocab.canon(t)
                if not c or written_alike(t, c):
                    continue
                if rel in pair_pos and pair_pos[rel][1] not in (
                        vocab.entries[c].get('pos') or []):
                    continue
                if rel in ('rel_jja', 'rel_jjb'):
                    links.add('with', w, c, 'datamuse',
                              1.5 if place < 10 else 1.0 if place < 20 else 0.6)
                else:
                    links.add('with', w, c, 'dmtrg', 0.5 if place < 20 else 0.3)


def cefrj_links(links, vocab, path, freq_rank):
    topics = collections.defaultdict(list)
    with open(path, encoding='utf-8-sig') as f:
        for r in csv.DictReader(f):
            w = vocab.canon(r['headword'])
            if not w:
                continue
            for col in ('CoreInventory 1', 'CoreInventory 2', 'Threshold'):
                if r.get(col):
                    topics[(col, r[col])].append(w)
    for members in topics.values():
        members = sorted(set(members), key=lambda x: freq_rank.get(x, 10**9))
        for a in members:
            for b in members[:40]:
                links.add('topic', a, b, 'cefrj', 0.4)


# --------------------------------------------------------------------- rules

LOWER: set = set()

# pairs to say the sources of, as the builder meets them: WHY="a amp,us america"
WHY = [set(p.split()) for p in os.environ.get('WHY', '').split(',') if p.strip()]
# what was turned down for some words' Same meaning and Same topic, and why:
# REJECTED=out.json REJECTED_FOR="gloat anticipated"
REJECTED = {} if os.environ.get('REJECTED') else None
REJECTED_FOR = set(os.environ.get('REJECTED_FOR', '').split())
# a Wiktionary group's words left out of it: CATS=out.tsv
CATS_LOG = [] if os.environ.get('CATS') else None
# where each kept topic came from, its own side's: TOPIC_WHY=out.tsv
TOPIC_LOG = {} if os.environ.get('TOPIC_WHY') else None
# where a thin row's filling came from: SPARE=out.tsv
SPARE_LOG = {} if os.environ.get('SPARE') else None
SPARE_USED: list = []
# and the fillings Datamuse's "means like" refused: out.tsv.unmeant
SPARE_UNMEANT: list = []
STRONG = {'syn': {'wn', 'wikt'}, 'opp': {'wn', 'wikt'},
          'fam': {'wn', 'cambridge', 'morphynet', 'wikt'}}


RARE = {'wn2', 'wikt2', 'woo2'}
SELDOM = {'wnseldom', 'wiktseldom', 'wooseldom'}
# a source's parts, one source: Wiktionary's "quick" and its "dead" saying
# the two are opposites are one say-so
ONE_SOURCE = {'wnpos': 'wn', 'wn2': 'wn', 'wnseldom': 'wn', 'wnlex': 'wn',
              'wiktpos': 'wikt', 'wikt2': 'wikt', 'wiktseldom': 'wikt',
              'wentry': 'wikt', 'woo2': 'wooordhunt',
              'wooseldom': 'wooordhunt'}


def said(mask):
    return {s for s in SOURCES if mask & BIT[s]} - {'first'}


# dictionaries whose synonyms are of no meaning in particular
FLAT = {'yandex', 'diki'}
# a dictionary's vote for a synonym of a word's main meanings
DICT_VOTES = {'yandex', 'diki', 'wooordhunt'}
# a Same meaning row of fewer is filled from one dictionary's synonyms
THIN = 4


def rare_only(own) -> bool:
    """Whether a word's own entries have the other word only in its rare
    meanings: "heel" has "cad" in its third, "hold" has "appreciation" in a
    second noun's and "deem" in a fifth verb's - or in a part of speech it
    seldom is, whatever a dictionary's list of no meaning in particular
    says beside them: "heel", a ship's heeling over, has "list". The other
    word, whose first meaning it may be, keeps it."""
    mine = said(own) - {'wthes'}
    if mine & SELDOM:
        return mine <= RARE | SELDOM | FLAT
    return bool(mine) and mine <= RARE


def accepted(row, a, b, mask, score) -> bool:
    srcs = said(mask)
    if row in ('syn', 'opp'):
        if srcs & STRONG[row]:
            return True
        votes = srcs - {'wthes'}
        sources = {ONE_SOURCE.get(x, x) for x in votes}
        # two sources, or a thesaurus's list and one that is not of a rare
        # meaning: "absolutely" - "completely"
        return len(sources) >= 2 or (
            'wthes' in srcs and len(sources) == 1 and not votes <= RARE)
    if row == 'fam':
        if not srcs & STRONG['fam']:
            return False
        loose = bool(srcs & {'wn', 'cambridge'})
        return family_alike(a, b, LOWER, loose)
    if row == 'with':
        return score >= 1.0
    return False  # a topic is each word's own: build()


def fold(c, form_of, wn, vocab):
    """A form is folded into its word, unless it is a word of its own."""
    bases = form_of.get(c.lower())
    if not bases:
        return c
    own = wn.lemma_pos.get(c, set())
    if own - {'v'}:
        return c  # "broken", "building": words of their own
    for b in sorted(bases):
        if b in vocab:
            return b
    return c


def build(args):
    words = load_json(ASSETS / 'words.json')['words']
    vocab = Vocab(words)
    LOWER.update(w.lower() for w in vocab.order)
    word_full = load_json(ASSETS / 'word_full.json')
    irregular = load_json(ASSETS / 'irregular_verbs.json')

    # how common a word is: the frequency list's place, else the vocabulary's
    freq_rank = {}
    with open(args.freq, encoding='utf-8') as f:
        for r in csv.DictReader(f):
            c = vocab.canon(r['word'])
            if c and c not in freq_rank:
                freq_rank[c] = int(r['word_id'])
    base = len(freq_rank) + 200000
    for i, w in enumerate(vocab.order):
        freq_rank.setdefault(w, base + i)

    pos_use(vocab, args.freq)
    if os.path.exists(args.sense_tags):
        with open(args.sense_tags, encoding='utf-8') as f:
            for line in f:
                key, _, _, count = line.split()
                SENSE_TAGS[key] = int(count)
    print('WordNet...', file=sys.stderr)
    wn = WordNet(args.oewn)
    WN_WORDS.update(wn.entries)
    # a part of speech SemCor never met a word in, where it met it twenty
    # times or more as another, and not a main one: no topics of its own -
    # "go", a noun (a turn of duty: watch, trick) and an adjective ("all
    # systems go": spaceship), "see", a bishop's (pope, parish), "like", a
    # kind (genus, genre). Under 3% of its uses by the counts, it is one the
    # word seldom is ("take", the money taken: proceeds, payoff) - the 3
    # million uses that keep "book", to book, had kept it - but not "only",
    # an adjective in 15% of them ("the only one": sole, single), nor
    # "content", satisfied, in 12%
    for w in vocab.order:
        met, has = collections.Counter(), set()
        for pos, i, s in wn.senses(w):
            has.add(POS_NAME.get(pos))
            met[POS_NAME.get(pos)] += SENSE_TAGS.get(s['id']) or 0
        if sum(met.values()) < 20:
            continue
        own = vocab.entries[w].get('pos') or []
        for p in has:
            if p in own and met[p] == 0 and not is_main(w, p, own):
                UNMET.setdefault(w, set()).add(p)
                if POS_SHARE.get(w, {}).get(p, 1.0) < 0.03:
                    RARE_POS.setdefault(w, set()).add(p)
    form_of = build_forms(vocab, word_full, irregular, args.kaikki, wn.entries)
    links = Links(vocab, lambda c: fold(c, form_of, wn, vocab))
    swow_cues = set()
    wordnet_links(links, vocab, wn, freq_rank)
    print('Wiktionary...', file=sys.stderr)
    kaikki_links(links, vocab, args.kaikki)
    word_full_links(links, vocab, word_full)
    print('dictionaries...', file=sys.stderr)
    dictionary_links(links, vocab)
    if os.path.exists(args.morphynet):
        morphynet_links(links, vocab, args.morphynet)
    if os.path.exists(args.conceptnet):
        print('ConceptNet...', file=sys.stderr)
        conceptnet_cache(args.conceptnet, args.conceptnet_cache, vocab)
        conceptnet_links(links, form_of, args.conceptnet_cache)
    cefrj_links(links, vocab, args.cefrj, freq_rank)
    if os.path.exists(args.blocklist):
        with open(args.blocklist, encoding='utf-8') as f:
            SENSITIVE.update(x.strip().lower() for x in f
                             if x.strip() and ' ' not in x.strip())
    if os.path.exists(args.swow):
        print('Small World of Words...', file=sys.stderr)
        swow_cues = swow_links(links, vocab, args.swow,
                               identity_words(vocab, wn, args.wikt_topics),
                               load_json(ASSETS / 'ipa.json'))
    if os.path.exists(args.datamuse):
        print('Datamuse...', file=sys.stderr)
        datamuse_links(links, vocab, args.datamuse)
    if os.path.exists(args.kaikki_full):
        print('Wiktionary topics...', file=sys.stderr)
        wikt_topics_cache(args.kaikki_full, args.wikt_topics, vocab)
        wikt_topic_links(links, vocab, args.wikt_topics, freq_rank)

    # a word's own forms
    forms_of_head = collections.defaultdict(set)
    for f, bases in form_of.items():
        for b in bases:
            forms_of_head[b].add(f)

    # a word of the grammar - "a", "in", "us", "he", "or" - or a letter, "I":
    # the sources' topics and companions of one are another word's, written
    # alike - a letter's, a symbol's: "a" the letter (alpha, bee), "I" iodine
    # (oxygen, chlorine), "he" a Hebrew letter (nun, shin) - and so are a
    # dictionary's synonyms ("a": amp, "in": inch, "us": America) and
    # WordNet's of a letter ("I": one, ace)
    def grammar_word(w):
        own = vocab.entries[w].get('pos') or []
        return len(w) == 1 or bool(own) and own[0] in CLOSED

    grammar = {i for i, w in enumerate(vocab.order) if grammar_word(w)}
    letters = {i for i, w in enumerate(vocab.order) if len(w) == 1}
    letter_bits = (BIT['wn'] | BIT['wnpos'] | BIT['wn2'] | BIT['wnseldom'] |
                   BIT['wiktpos'] | BIT['wikt2'] | BIT['wiktseldom'] |
                   BIT['wentry'])
    told = letter_bits | BIT['wikt']

    # every link both ways: a pair's votes from either side
    rows = {w: {r: {} for r in ROWS} for w in vocab.order}
    # what one dictionary alone has for a word's Same meaning: a thin row's
    # filling ("gloat": exult; "thinker": philosopher, intellect)
    spare = collections.defaultdict(dict)
    # a word's synonyms of its own rare meanings only - kept out of its Goes
    # with too, where people's associations brought them
    rare_pairs = set()

    def main_of(x):
        return MAIN_POS.get(x) or set((vocab.entries[x].get('pos') or [])[:1])

    def by_seldom_pos(x, y, theirs):
        """Whether a word that seldom is a part of speech it has - "dog", a
        verb - is to take another's word for a synonym it has none of its
        own for: only on two sources' word ("slope", for "hill": Wiktionary
        and Yandex) - one alone was mostly of the seldom part ("harass") or
        of no meaning in particular ("thingy", for "machine", "gun") - or on
        one's, where the two share a main part of speech and Datamuse's
        "means like" has them ("take", seldom a noun: tolerate, endure)."""
        if not RARE_POS.get(x):
            return False
        votes = said(theirs) - {'wthes'}
        if len({ONE_SOURCE.get(v, v) for v in votes}) >= 2:
            return False
        return not (main_of(x) & main_of(y) and means_like(x, y))
    n = links.n
    for x in sorted({x for p in WHY for x in p}):
        if x in vocab.entries:
            print(f'why {x}: main {sorted(MAIN_POS.get(x) or [])} rare '
                  f'{sorted(RARE_POS.get(x) or [])}', file=sys.stderr)
    for row in ROWS:
        v = links.v[row]
        for key in list(v):
            a, b = divmod(key, n)
            back = b * n + a
            if back in v and back < key:
                continue  # met from the other side
            m1, s1 = v[key]
            m2, s2 = v.get(back, (0, 0.0))
            mask, score = m1 | m2, max(s1, s2) + 0.25 * min(s1, s2)
            wa, wb = vocab.order[a], vocab.order[b]
            if a in grammar or b in grammar:
                if row in ('topic', 'with'):
                    continue
                if a in letters or b in letters:
                    # WordNet's and Wiktionary's rarer meanings of a letter
                    # are a letter's, a numeral's, a symbol's: "I", one
                    m1 &= ~letter_bits
                    m2 &= ~letter_bits
                    mask = m1 | m2
                if row in ('syn', 'opp') and not mask & told:
                    continue
            if wb.lower() in forms_of_head[wa] or \
                    wa.lower() in forms_of_head[wb]:
                continue
            to_a = to_b = accepted(row, wa, wb, mask, score)
            if row == 'with':
                # a word people were asked about takes what they said for
                # it, not what they said for another: "cad" - heel, which
                # "heel" is in a meaning it seldom has
                for x, own, other, ok in ((wa, m1, m2, 'a'), (wb, m2, m1, 'b')):
                    if x in swow_cues and not said(own) - {'wthes'} and \
                            said(other) == {'swow'}:
                        if ok == 'a':
                            to_a = False
                        else:
                            to_b = False
                # nor what its own rare meanings bring: "heel", a cad
                to_a = to_a and (a, b) not in rare_pairs
                to_b = to_b and (b, a) not in rare_pairs
            if row == 'topic':
                # each word's topics from its own meanings and groups, enough
                # of them: "git" is a kind of person "dog" is in a second
                # meaning, and keeps it; "dog" has wolf and puppy of its own
                to_a, to_b = s1 >= 0.6, s2 >= 0.6
            elif row == 'syn':
                # (a word that seldom is a part of speech it has takes
                # nothing from the other's entries alone: "harass" has "dog"
                # for a verb "dog" seldom is)
                if rare_only(m1):
                    rare_pairs.add((a, b))
                if rare_only(m2):
                    rare_pairs.add((b, a))
                to_a = to_a and not rare_only(m1) and not (
                    not said(m1) - {'wthes'} and by_seldom_pos(wa, wb, m2))
                to_b = to_b and not rare_only(m2) and not (
                    not said(m2) - {'wthes'} and by_seldom_pos(wb, wa, m1))
            elif row == 'opp' and to_a:
                # an opposite both ways: each word's own entries having it,
                # in whatever meaning ("demand" - "supply", a second noun's),
                # or one's in a first meaning and the other's in none
                # rarer - not "hold" for "animate", nor "deem"
                to_a = to_b = bool(said(m1) - {'wthes'}) and bool(
                    said(m2) - {'wthes'}) or not (
                        rare_only(m1) or rare_only(m2))
            if WHY and ({wa, wb} in WHY):
                print(f'why {row} {wa} {sorted(said(m1))} / {wb} '
                      f'{sorted(said(m2))}: {round(score, 2)} {to_a} {to_b}',
                      file=sys.stderr)
            # the words more sources agree on first, a rare meaning's last
            # ("cold": interested, awake) - and a word's first meaning's
            # before them all ("qualified": certified, before restricted)
            if row == 'syn':
                for x, y, own, ok in ((wa, wb, m1, to_a), (wb, wa, m2, to_b)):
                    mine = said(own) - {'wthes'}
                    theirs = said(m2 if x == wa else m1)
                    # one dictionary - but both words' entries in it saying
                    # so: "coast" has "waterfront" and "waterfront" "coast"
                    if not ok and mine and mine <= DICT_VOTES and \
                            mine & theirs:
                        spare[x][y] = score
                        if SPARE_LOG is not None:
                            SPARE_LOG[(x, y)] = sorted(mine)
            if REJECTED is not None and row in ('syn', 'topic'):
                for x, y, own, ok in ((wa, wb, m1, to_a), (wb, wa, m2, to_b)):
                    if not ok and x in REJECTED_FOR:
                        REJECTED.setdefault(x, {}).setdefault(row, []).append(
                            [y, sorted(said(own)), round(score, 2)])
            weak = mask & (BIT['wn2'] | BIT['wnpos'] | BIT['wnseldom'] |
                           BIT['wikt2'] | BIT['wiktpos'] | BIT['wiktseldom'] |
                           BIT['wthes'] | BIT['wentry'] | BIT['woo2'] |
                           BIT['wooseldom'] | BIT['cnwikt'] | BIT['cefrj'] |
                           BIT['dmtrg'] | BIT['dmml'])
            rank = (2.0 * bin(mask & ~weak & ~BIT['first']).count('1') +
                    0.5 * bin(weak).count('1') + score)
            rank_a = rank_b = rank
            if row == 'with':
                # a word's own first: what people said for it and its own
                # pairs, before what it was said for or paired with in the
                # other's ("able": will, before "harness" - whose adjectives
                # had "able", Google Books' "able to harness" without "to")
                rank_a = rank - score + s1 + 0.25 * s2
                rank_b = rank - score + s2 + 0.25 * s1
            if to_a:
                rows[wa][row][wb] = rank_a + (3.0 if m1 & BIT['first'] else 0)
            if to_b:
                rows[wb][row][wa] = rank_b + (3.0 if m2 & BIT['first'] else 0)
            if TOPIC_LOG is not None and row == 'topic':
                TOPIC_LOG[(wa, wb)] = sorted(said(m1))
                TOPIC_LOG[(wb, wa)] = sorted(said(m2))
        links.v[row] = None

    # each row's words, and the pairs the forms rule takes out - both ways,
    # so that an opposite stays an opposite of its opposite
    kept = {}
    dropped = set()
    for w in vocab.order:
        if w.lower() in RUDE:
            continue  # a rude word has no rows, as it is in none
        r = rows[w]
        if len(r['syn']) < THIN and spare.get(w):
            # a thin Same meaning filled from the word's own dictionary - a
            # word of its main part of speech, not of its family nor a form,
            # after the row's own
            main = MAIN_POS.get(w) or set((vocab.entries[w].get('pos')
                                           or [])[:1])
            # (one already in a lower row moves up: "coffee"'s Goes with
            # has words that are its synonyms too)
            have = {b for row in ('syn', 'opp', 'fam') for b in r[row]}
            fill = sorted(
                ((b, sc) for b, sc in spare[w].items()
                 if b not in have and b.lower() not in RUDE and
                 main & set(vocab.entries[b].get('pos') or []) and
                 b.lower() not in forms_of_head[w] and
                 w.lower() not in forms_of_head[b] and
                 not family_alike(w, b, LOWER, True)),
                key=lambda x: (-x[1], freq_rank.get(x[0], 10**9)))
            if SPARE_LOG is not None:
                SPARE_UNMEANT.extend(
                    (w, b) for b, _ in fill[:THIN - len(r['syn'])]
                    if MEANS_LIKE and not means_like(w, b))
            # and Datamuse's "means like" too: Yandex's both ways were "heel"
            # - toe, stud, scum
            fill = [(b, sc) for b, sc in fill
                    if not MEANS_LIKE or means_like(w, b)]
            for b, sc in fill[:THIN - len(r['syn'])]:
                r['syn'][b] = sc / 100
                if SPARE_LOG is not None:
                    SPARE_USED.append((w, b, '+'.join(SPARE_LOG[(w, b)])))
        placed = {}
        for row in PRIORITY:
            for b, score in r[row].items():
                if b not in placed:
                    placed[b] = row
        # "ending" when "end" is there; "starting" when "start" is (only a
        # form that is a word of its own in the word's own part of speech
        # stays: "least" for "most", "beginning" for "end" - but not
        # "starting" for "begin", a verb, beside "start")
        own = set(vocab.entries[w].get('pos') or []) - {'verb'}
        kept[w] = {}
        for row in ROWS:
            items = [(b, s) for b, s in r[row].items()
                     if placed[b] == row and b.lower() not in RUDE and
                     b.lower() not in SENSITIVE and not (
                         # an opposite both ways: none of a bad word's
                         row == 'opp' and w.lower() in SENSITIVE) and not (
                         # an insult goes with nothing: "people" - stupid,
                         # ConceptNet's crowd too
                         row == 'with' and b.lower() in INSULTS) and not (
                         w.lower() in PEOPLE_COLOURS and b.lower() in CHARGED
                         or b.lower() in PEOPLE_COLOURS and
                         w.lower() in CHARGED)]
            inrow = {b for b, _ in items}
            for b, _ in items:
                if form_of.get(b.lower(), set()) & inrow and not (
                        {POS_NAME[x] for x in wn.lemma_pos.get(b, set()) - {'v'}
                         if x in POS_NAME} & own):
                    dropped.add((row, w, b))
                    if row == 'opp':
                        # an opposite is one both ways; "game" for "played"
                        # stays, where "play" has it too
                        dropped.add((row, b, w))
            kept[w][row] = items

    out = {}
    for w, krows in kept.items():
        entry = {}
        for row, items in krows.items():
            items = [(b, s) for b, s in items if (row, w, b) not in dropped]
            items.sort(key=lambda x: (-round(x[1], 3),
                                      freq_rank.get(x[0], 10**9)))
            items = [b for b, _ in items[:CAP[row]]]
            if items:
                entry[row] = items
        if entry:
            out[w] = entry

    with open(Path(args.out) / 'related.json', 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    common = sorted(vocab.order, key=lambda x: freq_rank.get(x, 10**9))
    with open(Path(args.out) / 'frequency.json', 'w', encoding='utf-8') as f:
        json.dump(common, f, ensure_ascii=False, separators=(',', ':'))
    report(out, vocab, Path(args.out))
    if REJECTED is not None:
        with open(os.environ['REJECTED'], 'w', encoding='utf-8') as f:
            json.dump(REJECTED, f, ensure_ascii=False, indent=1)
    if SPARE_LOG is not None:
        with open(os.environ['SPARE'], 'w', encoding='utf-8') as f:
            f.writelines(f'{a}\t{b}\t{s}\n' for a, b, s in SPARE_USED)
        with open(os.environ['SPARE'] + '.unmeant', 'w',
                  encoding='utf-8') as f:
            f.writelines(f'{a}\t{b}\n' for a, b in SPARE_UNMEANT)
    if CATS_LOG is not None:
        with open(os.environ['CATS'], 'w', encoding='utf-8') as f:
            f.writelines(f'{a}\t{b}\t{c}\n' for a, b, c in CATS_LOG)
    if TOPIC_LOG is not None:
        with open(os.environ['TOPIC_WHY'], 'w', encoding='utf-8') as f:
            for w, entry in out.items():
                for b in entry.get('topic', []):
                    why = '+'.join(TOPIC_LOG.get((w, b), []))
                    f.write(f'{w}\t{b}\t{why}\n')


SAMPLES = """happy begin fast apple run big house dog coffee rain teacher eat
beautiful cold start sad red car book water friend buy walk school doctor
city money love angry hot small old good bad tree bird music play write
read phone day night light open close strong quick break bank""".split()


def report(out, vocab, where):
    n = len(vocab.order)
    print(f'\nwords: {n:,}; with a related word: {len(out):,} '
          f'({len(out) / n:.0%})')
    names = {'syn': 'Same meaning', 'opp': 'Opposite', 'fam': 'Word family',
             'topic': 'Same topic', 'with': 'Goes with'}
    for r in ROWS:
        have = [len(e[r]) for e in out.values() if r in e]
        print(f'{names[r]:13} {len(have):6,} words  '
              f'(median {sorted(have)[len(have) // 2] if have else 0}, '
              f'{sum(have):,} links)')
    size = os.path.getsize(where / 'related.json')
    print(f'related.json: {size / 1e6:.1f} MB\n')
    for w in SAMPLES:
        w = vocab.canon(w)
        e = out.get(w, {})
        lvl = vocab.entries[w]['levelName'].split(' ')[0] if w else ''
        print(f'{w}  ({lvl})')
        for r in ROWS:
            if r in e:
                print(f'  {names[r] + ":":14} {", ".join(e[r][:12])}'
                      + (f'  (+{len(e[r]) - 12})' if len(e[r]) > 12 else ''))
        print()


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--oewn', default=str(HOME / 'tools/dicts/oewn'))
    ap.add_argument('--kaikki', default=str(HOME / 'tools/dicts/kaikki_app.jsonl'))
    ap.add_argument('--morphynet', default=str(
        HOME / 'tools/dicts/morphynet/eng.derivational.v1.tsv'))
    ap.add_argument('--conceptnet', default=str(
        HOME / 'tools/dicts/conceptnet-5.7/conceptnet-assertions-5.7.0.csv.gz'))
    ap.add_argument('--conceptnet-cache', default=str(
        HERE / 'data' / 'conceptnet_en.tsv'))
    ap.add_argument('--kaikki-full', default=str(
        HOME / 'tools/dicts/kaikki-English.jsonl.gz'))
    ap.add_argument('--wikt-topics',
                    default=str(HERE / 'data' / 'wikt_topics_by_meaning.tsv'))
    ap.add_argument('--freq', default=str(HERE / 'data' / 'words.csv'))
    ap.add_argument('--cefrj', default=str(HERE / 'wordlists' / 'cefrj-main.csv'))
    ap.add_argument('--sense-tags', default=str(
        HOME / 'tools/dicts/wn31/dict/index.sense'))
    ap.add_argument('--blocklist', default=str(
        HOME / 'tools/dicts/ldnoobw/en'))
    ap.add_argument('--swow', default=str(
        HOME / 'tools/dicts/swow/strength.SWOW-EN.R123.20180827.csv'))
    ap.add_argument('--datamuse', default=str(
        HOME / 'tools/dicts/datamuse/datamuse.jsonl'))
    # where the two files go: the app's assets, or a trial's directory
    ap.add_argument('--out', default=str(ASSETS))
    build(ap.parse_args())
