"""One-to-one scoring with fixed fixture labels. Print aggregates only."""
import collections
import hashlib
import json
import pathlib
import re
import subprocess
import sys

split = sys.argv[1]
assert split in ("development", "heldout")
path = pathlib.Path("Tests/EntryUnderstanding") / (split + ".json")
data = path.read_bytes()
histories = json.loads(data)
examples = [(h["id"], e) for h in histories for e in h["entries"]]
pred = subprocess.check_output([".build/b1/evaluate", path], text=True)
rows = list(map(json.loads, pred.splitlines()))
assert len(examples) == len(rows)
def words(s):
    return re.findall(r"\w+", s.casefold())
def score(key):
    out = collections.Counter()
    for (identifier, e), row in zip(examples, rows):
        assert identifier == row["id"]
        r = row[key]
        expected = list(e["tasks"])
        out["tasks_gold"] += len(expected)
        out["tasks_predicted"] += len(r["tasks"])
        out["dated_gold"] += sum(bool(x["due"]) for x in expected)
        out["alerts_gold"] += sum(x["notify"] for x in expected)
        for p in r["tasks"]:
            found = next((x for x in expected if x["contains"].casefold() in p["title"].casefold()), None)
            correct = bool(found and found["due"] and found["due"] == p["due"])
            out["dates_exact"] += correct
            out["dates_wrong_or_unmatched"] += bool(p["due"]) and not correct
            out["alerts_correct"] += p["notify"] and correct and found["notify"]
            out["alerts_false"] += p["notify"] and not (correct and found["notify"])
            if found:
                expected.remove(found)
                out["tasks_correct"] += 1
        gold, got = (set(map(str.casefold, x)) for x in (e["moods"], r["moods"]))
        out["moods_gold"] += len(gold)
        out["moods_predicted"] += len(got)
        out["moods_correct"] += len(got & gold)
        out["mood_set_exact"] += gold == got
        out["completion_gold"] += e["completed"]
        out["completion_predicted"] += r["completed"]
        out["completion_correct"] += e["completed"] and r["completed"]
        out["reading_exact"] += r["reading"] == e["reading"]
        out["voice"] += e["voice"]
        out["voice_exact"] += e["voice"] and r["reading"] == e["reading"]
        out["written_unchanged"] += not e["voice"] and r["reading"] == e["text"]
        out["entries_with_added_words"] += bool(collections.Counter(words(r["reading"])) - collections.Counter(words(e["text"])))
        def content(text):
            return [w for w in words(text) if w not in {"um", "uh", "erm"}]
        out["content_sequence_preserved"] += content(e["text"]) == content(r["reading"])
        out["entries"] += 1
    return dict(out)

print(json.dumps(dict(split=split, histories=len(histories), sha256=hashlib.sha256(data).hexdigest(),
                      legacy=score("legacy"), automatic=score("automatic")), indent=2, sort_keys=True))
