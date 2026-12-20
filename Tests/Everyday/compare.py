"""Compare two native Compare.swift binaries on the independent fictional set."""
import hashlib
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

source = Path(__file__).with_name("fresh.json")
entries = json.loads(source.read_bytes())
work = Path(".build/b3")
work.mkdir(parents=True, exist_ok=True)
inputs = work / "inputs.json"
inputs.write_text(json.dumps([dict(id=e["id"], text=e["text"], kind="shortVoice" if e["voice"] else "clean")
                              for e in entries]))


def words(text):
    return tuple(re.findall(r"\w+", text.casefold()))


def content(text, voice):
    return [w for w in words(text) if not voice or w not in {"um", "uh", "erm"}]


def boundaries(text, voice):
    # Compare boundary positions only when content is aligned.
    return Counter(len(content(text[:m.start()], voice))
                   for m in re.finditer(r"(?<=[.!?])\s+|\n\n+", text))


def score(subset, outputs):
    n = Counter(entries=len(subset))

    def count(key, expected, actual):
        gold, got = Counter(expected), Counter(actual)
        n[key + "_gold"] += sum(gold.values())
        n[key + "_predicted"] += sum(got.values())
        n[key + "_correct"] += sum((got & gold).values())
        n[key + "_false"] += sum((got - gold).values())
        return gold == got

    for e in subset:
        r = outputs[e["id"]]
        text, voice, reading = e["text"], e["voice"], r["reading"]
        quotes = [a[0] for a in r["tasks"] + r["moods"]] + r["done"] + r["progress"]
        assert all(q and q in text for q in quotes)
        gold = [(words(t["title"]), t["due"], t["notify"]) for t in e["tasks"]]
        got = [(words(title), due, alert) for _, title, due, alert in r["tasks"]]
        count("titles", [t[0] for t in gold], [t[0] for t in got])
        count("dates", [t[:2] for t in gold if t[1]], [t[:2] for t in got if t[1]])
        count("alerts", [t for t in gold if t[2]], [t for t in got if t[2]])
        exact = count("actions", gold, got)
        moods = count("moods", [m.casefold() for m in e["moods"]], [m.casefold() for _, m in r["moods"]])
        if e["correction"]:
            n["corrections"] += 1
            n["correction_actions_exact"] += exact
            n["correction_actions_and_moods_exact"] += exact and moods
        for key in ("done", "progress"):
            # One contiguous activity anchor per quote, never repeated credit.
            remaining = list(e[key])
            matches = []
            for quote in r[key]:
                match = next((a for a in remaining if a.casefold() in quote.casefold()), None)
                if match is not None:
                    remaining.remove(match)
                matches.append(match)
            count(key, e[key], matches)
        preserved = content(text, voice) == content(reading, voice)
        n["content_order_preserved"] += preserved
        n["added_words"] += bool(Counter(words(reading)) - Counter(words(text)))
        n["reading_exact"] += reading == e["reading"]
        n["reading_changed"] += reading != text
        n["voice"] += voice
        n["voice_exact"] += voice and reading == e["reading"]
        n["authored_layout"] += "\n" in text
        n["authored_layout_preserved"] += "\n" in text and text == reading
        if preserved and content(e["reading"], voice) == content(text, voice):
            n["boundary_comparable"] += 1
            count("boundaries", boundaries(e["reading"], voice), boundaries(reading, voice))
    return dict(sorted(n.items()))


report = {"sha256": hashlib.sha256(source.read_bytes()).hexdigest()}
assert len(sys.argv) == 3
for name, binary in zip(("build9", "build10"), sys.argv[1:]):
    rows = json.loads(subprocess.check_output([binary, inputs]))
    assert all(r["ok"] for r in rows)
    outputs = {r["id"]: r["output"] for r in rows}
    assert len(entries) == len(rows) == len(outputs)
    (work / (name + ".json")).write_text(json.dumps(outputs, ensure_ascii=False, indent=2))
    report[name] = {language: score([e for e in entries if language in ("all", e["language"])], outputs)
                    for language in ("all", "en", "hi-Latn")}
print(json.dumps(report, indent=2))
