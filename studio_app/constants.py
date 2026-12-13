"""Shared constants, themes, POS lists, CEFR defaults, and practice examples."""

from __future__ import annotations

from typing import Any, Dict, List, Tuple

PAGE_SIZE: int = 50

DEFAULT_LEVEL_NAMES: Dict[int, str] = {
    1: "A1 · Beginner",
    2: "A2 · Elementary",
    3: "B1 · Intermediate",
    4: "B2 · Upper-Intermediate",
    5: "C1 · Advanced",
    6: "C2 · Proficiency",
}

DEFAULT_POS_LIST: List[str] = [
    "noun",
    "verb",
    "adjective",
    "adverb",
    "pronoun",
    "preposition",
    "conjunction",
    "interjection",
    "determiner",
    "article",
    "auxiliary",
    "modal",
    "numeral",
    "particle",
    "phrasal verb",
    "idiom",
    "phrase",
]

PRACTICE_TYPES: List[Tuple[str, str]] = [
    ("multiple_choice", "Multiple Choice (1 correct from 4–6+ options)"),
    ("multi_select", "Multiple Selection (pick ALL correct answers)"),
    ("gap_fill", "Gap Fill (single or multiple valid answers for ___)"),
    ("word_order", "Word Order (arrange word tiles + distractors)"),
    ("sentence", "Sentence Builder (rows/slots — also enables Reverse!)"),
    ("word_type", "Word Type (pick 1 or ALL words of target POS)"),
]

PRACTICE_EXAMPLES: Dict[str, Dict[str, Any]] = {
    "multiple_choice": {
        "guide": (
            "Multiple Choice — Pick ONE right answer from 4, 5, 6+ plain-text options (A, B, C, D...).\n"
            "• Prompt: question or sentence with ___\n"
            "• Correct Answer: exact winning option\n"
            "• Options (one per line): include the correct answer + 3–5 wrong choices."
        ),
        "prompt": "The cat leaped silently ___ the kitchen counter.",
        "promptRu": "The cat leaped silently ___ the kitchen counter.",
        "promptPl": "Wybierz przyimek: The cat leaped silently ___ the kitchen counter.",
        "answer": "onto",
        "answers": [],
        "options": ["onto", "into", "at", "by", "through"],
        "distractors": ["into", "at", "by", "through"],
        "tokens": [],
        "rows_text": "",
        "pos": "",
        "explanation": "Use 'onto' for movement ending on top of a surface.",
        "explanationRu": "Используйте 'onto' для движения, заканчивающегося на поверхности.",
        "explanationPl": "Użyj 'onto' dla ruchu kończącego się na powierzchni.",
    },
    "multi_select": {
        "guide": (
            "Multiple Selection — Learner selects ALL correct answers (2 or more!) and presses Check.\n"
            "• Prompt: question asking to pick all correct options\n"
            "• Correct Answers (one per line or comma-separated): ALL winning options (2+)\n"
            "• All Options (one per line): include every correct answer + 2–4 wrong options."
        ),
        "prompt": "Select ALL natural fixed phrases with 'by' meaning accidentally:",
        "promptRu": "Выберите ВСЕ устойчивые фразы с 'by' со значением «случайно»:",
        "promptPl": "Wybierz WSZYSTKIE stałe wyrażenia z 'by' oznaczające «przypadkiem»:",
        "answer": "by chance, by accident, by mistake",
        "answers": ["by chance", "by accident", "by mistake"],
        "options": ["by chance", "by accident", "by mistake", "by a chance", "on accident"],
        "distractors": ["by a chance", "on accident"],
        "tokens": [],
        "rows_text": "",
        "pos": "",
        "explanation": "'by chance', 'by accident', and 'by mistake' use bare nouns after 'by'.",
        "explanationRu": "В выражениях 'by chance', 'by accident' и 'by mistake' после 'by' артикль не ставится.",
        "explanationPl": "W wyrażeniach 'by chance', 'by accident' i 'by mistake' po 'by' nie ma rodzajnika.",
    },
    "gap_fill": {
        "guide": (
            "Gap Fill — Fill a blank (___) in a sentence. Supports 1 answer OR multiple valid answers!\n"
            "• Prompt: sentence containing ___ where the missing word belongs\n"
            "• Correct Answer: main missing word (or add Extra Correct Answers below for multi-select!)\n"
            "• Distractors (comma-separated): 3–5 plausible wrong words."
        ),
        "prompt": "We can stay in touch ___ email or phone.",
        "promptRu": "We can stay in touch ___ email or phone.",
        "promptPl": "Uzupełnij lukę: We can stay in touch ___ email or phone.",
        "answer": "by",
        "answers": ["by", "via"],
        "options": [],
        "distractors": ["with", "at", "onto", "under"],
        "tokens": [],
        "rows_text": "",
        "pos": "",
        "explanation": "Both 'by email' and 'via email' work naturally for means of communication.",
        "explanationRu": "Оба варианта — 'by email' и 'via email' — естественны для средств связи.",
        "explanationPl": "Zarówno 'by email', jak i 'via email' są naturalne dla środków komunikacji.",
    },
    "word_order": {
        "guide": (
            "Word Order — Tap shuffled word tiles to assemble the sentence (with optional wrong distractor tiles!).\n"
            "• Prompt: instruction or translation hint\n"
            "• Correct Answer: complete English sentence\n"
            "• Word Tiles (optional, comma-separated): exact ordered tiles (auto-split from Answer if blank)\n"
            "• Distractors (comma-separated): extra wrong tiles mixed into the bank."
        ),
        "prompt": "Put the words in order: How comfortable his room was!",
        "promptRu": "Расставьте слова по порядку: Какой уютной была его комната!",
        "promptPl": "Ułóż słowa w kolejności: Jak wygodny był jego pokój!",
        "answer": "How comfortable his room was!",
        "answers": [],
        "options": [],
        "distractors": ["is", "what"],
        "tokens": ["How", "comfortable", "his", "room", "was!"],
        "rows_text": "",
        "pos": "",
        "explanation": "Exclamative 'How + adjective + subject + verb' keeps statement word order.",
        "explanationRu": "В восклицании 'How + прилагательное + подлежащее + глагол' сохраняется прямой порядок слов.",
        "explanationPl": "W zdaniu wykrzyknikowym 'How + przymiotnik + podmiot + czasownik' zachowujemy zwykły szyk.",
    },
    "sentence": {
        "guide": (
            "Sentence Builder — Pick one tile from each row in sequence (ALSO automatically unlocks Reverse practice!).\n"
            "• Prompt: sentence in learner's language to translate into English\n"
            "• Correct Answer: target English sentence\n"
            "• Rows (one row per word position): correct | wrong1 | wrong2  (use a/b for multiple accepted answers, e.g. don't/do not | doesn't)."
        ),
        "prompt": "We are having a party! (Translate / build phrase)",
        "promptRu": "Мы устраиваем вечеринку!",
        "promptPl": "Urządzamy przyjęcie!",
        "answer": "We are having a party",
        "answers": [],
        "options": [],
        "distractors": [],
        "tokens": ["We", "are", "having", "a", "party"],
        "rows_text": "We | I | They\nare | is | do\nhaving | have | had\na | the\nparty | car",
        "pos": "",
        "explanation": "'have a party' is dynamic, so Present Continuous ('are having') is natural.",
        "explanationRu": "'have a party' — динамическое событие, поэтому Present Continuous ('are having') естественен.",
        "explanationPl": "'have a party' ma znaczenie dynamiczne, więc Present Continuous ('are having') jest naturalny.",
    },
    "word_type": {
        "guide": (
            "Word Type (POS) — Pick ONE or ALL words matching the target Part of Speech (noun, verb, adjective, adverb...).\n"
            "• Target POS: part of speech the learner must pick\n"
            "• Correct Answer (+ optional Extra Correct Answers below for multi-select!)\n"
            "• Distractors (comma-separated): 3–4 words from OTHER parts of speech."
        ),
        "prompt": "",
        "promptRu": "",
        "promptPl": "",
        "answer": "grateful",
        "answers": ["grateful", "sincere"],
        "options": [],
        "distractors": ["empathy", "apologize", "warmly"],
        "tokens": [],
        "rows_text": "",
        "pos": "adjective",
        "explanation": "'grateful' and 'sincere' are adjectives; the others are noun, verb, and adverb.",
        "explanationRu": "'grateful' и 'sincere' — прилагательные; остальные слова — существительное, глагол и наречие.",
        "explanationPl": "'grateful' i 'sincere' to przymiotniki; pozostałe słowa to rzeczownik, czasownik i przysłówek.",
    },
}

HTML_LESSON_EXAMPLE = (
    "<h2>Lesson Grammar Summary</h2>\n"
    "<p>Use clean HTML headings, <b>bold</b>, <i>italics</i>, lists, and tables:</p>\n"
    "<table>\n"
    "  <thead><tr><th>Pattern</th><th>Meaning</th><th>Example</th></tr></thead>\n"
    "  <tbody>\n"
    "    <tr><td><b>by chance</b></td><td>accidentally</td><td>We met by chance.</td></tr>\n"
    "    <tr><td><b>by heart</b></td><td>from memory</td><td>She knows it by heart.</td></tr>\n"
    "  </tbody>\n"
    "</table>"
)

THEMES: Dict[str, Dict[str, str]] = {
    "dark": {
        "bg": "#14171f",
        "panel": "#1c202b",
        "surface": "#232836",
        "input_bg": "#11141b",
        "fg": "#e6eaf2",
        "muted": "#9aa4b8",
        "accent": "#4c8dff",
        "accent_fg": "#ffffff",
        "danger": "#e05260",
        "success": "#38b272",
        "border": "#2e3547",
        "select_bg": "#2b4d8f",
        "select_fg": "#ffffff",
    },
    "light": {
        "bg": "#f3f5f9",
        "panel": "#ffffff",
        "surface": "#e9edf5",
        "input_bg": "#ffffff",
        "fg": "#181d27",
        "muted": "#5a6478",
        "accent": "#2563eb",
        "accent_fg": "#ffffff",
        "danger": "#dc2626",
        "success": "#16a34a",
        "border": "#d0d7e3",
        "select_bg": "#dbeafe",
        "select_fg": "#1e3a8a",
    },
}
