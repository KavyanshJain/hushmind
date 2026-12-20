"""Score two native Compare.swift executables on frozen English journals."""
import hashlib
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

data = Path(__file__).with_name("unseen.json").read_bytes()
digest = hashlib.sha256(data).hexdigest()
assert digest == "3b25895308ccd8dd496a74d6ca52150abc4944f643abd503e86d05c8082a07ae"
entries = json.loads(data)
assert len(entries) == len(set(e["id"] for e in entries)) == 36
work = Path(sys.argv[3])
work.mkdir(parents=True, exist_ok=False)
inputs = work / "inputs.json"
inputs.write_text(json.dumps([dict(id=e["id"], text=e["text"], kind="shortVoice" if e["voice"] else "clean")
                              for e in entries]))


def words(text):
    return tuple(re.findall(r"\w+", text.casefold()))


def score(binary, name):
    rows = json.loads(subprocess.check_output([binary, inputs]))
    assert len(rows) == len(entries)
    (work / (name + ".json")).write_text(json.dumps(rows, ensure_ascii=False))
    counts = Counter()
    metrics = {}

    def compare(key, expected, predicted):
        gold, got = Counter(expected), Counter(predicted)
        n = metrics.setdefault(key, Counter())
        n["gold"] += sum(gold.values())
        n["predicted"] += sum(got.values())
        n["correct"] += sum((gold & got).values())
        n["false_positive"] += sum((got - gold).values())
        n["missed"] += sum((gold - got).values())
        return gold == got

    for e, row in zip(entries, rows):
        assert row["ok"] and row["id"] == e["id"]
        r = row["output"]
        quotes = [a[0] for a in r["tasks"] + r["moods"]] + r["done"] + r["progress"]
        assert all(q and q in e["text"] for q in quotes)
        counts["voice"] += e["voice"]
        counts["entries"] += 1
        counts["new_words"] += bool(Counter(words(r["reading"])) - Counter(words(e["text"])))
        counts["reading_exact"] += r["reading"] == e["reading"]
        gold = [(words(t["title"]), t["due"], t["notify"]) for t in e["tasks"]]
        got = [(words(t), d, a) for _, t, d, a in r["tasks"]]
        compare("titles", [t[0] for t in gold], [t[0] for t in got])
        compare("dates", [t[:2] for t in gold if t[1]], [t[:2] for t in got if t[1]])
        compare("alerts", [t for t in gold if t[2]], [t for t in got if t[2]])
        exact = compare("actions", gold, got)
        exact &= compare("moods", [m.casefold() for m in e["moods"]], [m.casefold() for _, m in r["moods"]])
        for key in ("done", "progress"):
            remaining = list(e[key])
            hits = []
            for quote in r[key]:
                match = next((s for s in remaining if s.casefold() in quote.casefold()), None)
                if match is not None:
                    remaining.remove(match)
                hits.append(match)
            exact &= compare(key, e[key], hits)
        if e["correction"]:
            counts["corrections"] += 1
            counts["correction_exact"] += exact
    return dict(counts=counts, **metrics)


print(json.dumps({"sha256": digest, "build10": score(sys.argv[1], "build10"),
                  "build11": score(sys.argv[2], "build11")}, indent=2, sort_keys=True))
