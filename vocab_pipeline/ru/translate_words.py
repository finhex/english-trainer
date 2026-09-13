#!/usr/bin/env python3
"""
Word-level Russian, with DeepL, for the words no dictionary translates.

    vocab_pipeline/.venv/bin/python vocab_pipeline/ru/translate_words.py [--hand]

Wiktionary, FreeDict and MUSE gave the words added from Cambridge and diki
their Russian where they had it; 490 were left with none ("aberrance",
"adroit", "ambulance chaser"). add_graded.py filled the same gap for its
batch the same way. A result with no Cyrillic in it (DeepL hands back "APB"
for "APB") is not kept. The key is read by translate_deepl.get_key and never
printed.
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from translate_deepl import endpoint, get_key, translate_batch  # noqa: E402

ASSETS = HERE.parent.parent / "app" / "assets"

# DeepL's word-level guesses that were read and found wrong: false friends
# ("aspirant" is not "аспирант"), a non-word ("рапацита"), a wrong ending
# ("ценовое сговор"), the wrong sense ("break-in" as "обкатка").
HAND = {
    "an": "неопределённый артикль (перед гласным звуком)",
    "aspirant": "претендент",
    "barnstorm": "ездить с агитационным турне",
    "bite-size": "маленький, на один укус",
    "break-in": "взлом",
    "butchery": "бойня",
    "conditionality": "обусловленность",
    "dimly": "тускло",
    "doable": "выполнимый",
    "edacity": "прожорливость",
    "frizz": "мелкие кудряшки",
    "hardily": "стойко",
    "homicidal": "склонный к убийству",
    "impoundment": "изъятие",
    "insensible": "бесчувственный",
    "lineal": "прямой (о родстве)",
    "litigious": "сутяжнический",
    "lockup": "камера предварительного заключения",
    "novation": "новация (замена обязательства)",
    "percussive": "ударный",
    "perpetuity": "бессрочность",
    "pestilent": "губительный",
    "rapacity": "жадность",
    "rotund": "полный",
    "shrivel": "сморщиваться",
    "stultify": "делать бессмысленным",
    "testate": "оставивший завещание",
    "tortfeasor": "причинитель вреда",
    "uncommitted": "не определившийся",
    "whistle-stop": "полустанок",
    "price-fixing": "ценовой сговор",
    "ambulance chaser": "адвокат, наживающийся на пострадавших",
    "disreputable": "пользующийся дурной славой",
    "appellee": "ответчик по апелляции",
    "misrule": "плохое управление",
    "pro se": "лично, без адвоката (в суде)",
    # the last 20, which DeepL leaves as they are: abbreviations, law Latin,
    # and names WordNet lists in lower case (its "neumann" is von Neumann)
    "bos": "бык (зоол. род Bos)",
    "eff": "(эвфемизм) трахать",
    "acc": "Боевое авиационное командование ВВС США",
    "cps": "герц (циклов в секунду)",
    "neumann": "фон Нейман (американский математик)",
    "dat": "цифровая аудиокассета (DAT)",
    "orr": "Орр (канадский хоккеист)",
    "tut": "цокать языком (в знак неодобрения)",
    "pow": "военнопленный",
    "APB": "ориентировка для всех постов",
    "PAC": "комитет политических действий",
    "amicus curiae": "«друг суда», независимый консультант суда",
    "de novo": "заново, с самого начала",
    "ex parte": "в одностороннем порядке",
    "malum prohibitum": "деяние, запрещённое законом, но не дурное само по себе",
    "nolo contendere": "заявление «не оспариваю обвинение»",
    "per curiam": "от имени всего суда",
    "skyjack": "угонять самолёт",
    "ultra vires": "с превышением полномочий",
    "voir dire": "предварительный опрос присяжных",
}


def main():
    words_doc = json.loads((ASSETS / "words.json").read_text(encoding="utf-8"))
    overlay = json.loads((ASSETS / "word_ru.json").read_text(encoding="utf-8"))
    todo = [w for w in words_doc["words"] if not w["ru"] and not overlay.get(w["word"])]
    print(f"words without Russian: {len(todo)}")
    got = {}
    # --hand applies only the hand-written table, without calling DeepL
    key = None if "--hand" in sys.argv else get_key()
    for i in range(0, len(todo) if key else 0, 45):
        batch = [w["word"] for w in todo[i:i + 45]]
        for src, ru in zip(batch, translate_batch(endpoint(key), key, batch)):
            ru = ru.strip()
            if re.search("[А-Яа-яЁё]", ru) and ru.lower() != src.lower():
                got[src] = ru
    got.update({w: t for w, t in HAND.items() if any(x["word"] == w for x in todo)})
    for w in todo:
        if w["word"] in got:
            w["ru"] = [got[w["word"]]]
            overlay[w["word"]] = [got[w["word"]]]
    (ASSETS / "words.json").write_text(json.dumps(words_doc, ensure_ascii=False), encoding="utf-8")
    (ASSETS / "word_ru.json").write_text(json.dumps(overlay, ensure_ascii=False), encoding="utf-8")
    left = [w["word"] for w in todo if w["word"] not in got]
    print(f"translated: {len(got)}; still none: {len(left)} {left[:30]}")


if __name__ == "__main__":
    main()
