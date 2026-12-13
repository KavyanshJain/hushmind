"""Reconcile the preserved 3.2A aggregates with v2 metrics using targeted quality replays."""

import argparse
from collections import defaultdict
from dataclasses import asdict
from hashlib import sha256
import json
from pathlib import Path
import platform
import sqlite3
import tempfile

from dataset import generate, load_challenge, question_diversity, validate
from metrics import COLUMNS, GENERATION, METRIC_VERSION, SELECTION_COLUMNS, quotient
from report import write_corrected_tables
from retrieval import Store, input_provenance
from run import CHALLENGE, CONFIGS, FULL, fingerprint, score_rankings, stable_sample


REPLAYS = {
    "heldout-5843-3000": ("bm25", "aliases", "fusion", "combined"),
    "challenge": ("bm25", "aliases", "fusion", "fusion_graph", "combined"),
}
V1_FIELDS = {
    "empty_rankings": "abstentions",
    "empty_on_unanswerable": "correct_abstentions",
    "nonempty_without_gold": "answered_without_gold",
    "returned_positions": "returned",
    "known_relevant_returned": "known_relevant",
    "current_questions": "obsolete_questions",
    "current_forbidden_active_hits": "obsolete_results",
    "known_superseded_correction_hits": "correction_reversals",
    "identity_forbidden_hits": "identity_merges",
    "private_results": "privacy_leaks",
    "duplicate_positions": "duplicates",
    "candidate_relevance_10": "evidence_attribution_10",
    "relevant_candidate_ids_10": "attribution_relevant_10",
    "candidate_positions_10": "attribution_returned_10",
    "any_gold_10": "answers_supported_10",
}


def from_v1(columns, values):
    old = dict(zip(columns, values))
    if old["duplicates"]:
        raise ValueError("Rows containing duplicates require replay under v2 rank metrics")
    output = {name: old.get(V1_FIELDS.get(name, name)) for name in COLUMNS}
    output["unanswerable_nonempty"] = old["unanswerable"] - old["correct_abstentions"]
    return output


def question_inventory(historical):
    generated, sampled = {}, set()
    runs = {}
    largest_by_seed = {}
    for _, seed, size, _ in FULL:
        largest_by_seed[seed] = max(size, largest_by_seed.get(seed, 0))
    # All assigned scenario IDs and text are available in the first 144 stories.
    # Larger corpora add background distractors but do not assign new questions.
    by_seed = {
        seed: generate(seed, min(size, 22 * 144)).questions for seed, size in largest_by_seed.items()
    }
    budgets = {(split, seed, size): budget for split, seed, size, budget in FULL}
    challenge = load_challenge(CHALLENGE)
    repeated = 0
    for key, run in historical["runs"].items():
        seed = run["seed"]
        if seed is None:
            questions = ranked = challenge.questions
        else:
            size = run["entries"]
            questions = by_seed[seed][:12 * (size // 22)]
            ranked = stable_sample(questions, budgets[(run["split"], seed, size)], seed)
            generated.update((question.id, question) for question in questions)
        if len(questions) != run["generated_questions"] or len(ranked) != run["sampled_questions"]:
            raise ValueError(f"Inventory no longer matches the preserved fixture schedule for {key}")
        ids = {question.id for question in ranked}
        repeats = len(ids.intersection(sampled))
        repeated += repeats
        runs[key] = {
            "available": question_diversity(questions, "generated" if seed else challenge.origin),
            "executed": question_diversity(ranked, "generated" if seed else challenge.origin),
            "question_ids_previously_executed": repeats,
        }
        sampled.update(ids)
    return {
        "generated": question_diversity(list(generated.values()), "generated"),
        "independently_authored": question_diversity(challenge.questions, challenge.origin),
        "repeated_question_run_instances": repeated,
        "distinct_executed_question_ids": len(sampled),
        "runs": runs,
    }


def replay(historical):
    output = {}
    for key, names in REPLAYS.items():
        fixture = historical["runs"][key]
        corpus = generate(fixture["seed"], fixture["entries"]) if fixture["seed"] else load_challenge(CHALLENGE)
        validate(corpus)
        assert len(corpus.questions) == fixture["sampled_questions"]
        with tempfile.TemporaryDirectory(prefix="fictional-metric-replay-") as directory:
            store = Store(Path(directory) / "fixture.sqlite3", corpus)
            results = {}
            try:
                for name in names:
                    config = CONFIGS[name]
                    if asdict(config) != historical["configuration"][name]:
                        raise ValueError(f"{name} differs from the preserved configuration")
                    rankings, returned = zip(*(store.query(q, config, include_candidates=True) for q in corpus.questions))
                    result = score_rankings(corpus, corpus.questions, config, rankings, returned)
                    replayed = result.get("gated_output_quality", result["quality"])
                    # Compare every retained stratum, using the post-gate result
                    # for comparison with the legacy full-output baseline.
                    differences = defaultdict(dict)
                    for group, expected_row in fixture["variants"][name]["quality"].items():
                        expected = from_v1(historical["quality_columns"], expected_row)
                        for field, actual in zip(COLUMNS, replayed[group]):
                            if expected[field] is not None and actual != expected[field]:
                                differences[group][field] = {"v1": expected[field], "v2": actual}
                    if result["quality"]["all"][COLUMNS.index("questions")] != fixture["sampled_questions"]:
                        raise ValueError(f"Incomplete replay for {key} {name}")
                    result["legacy_aggregate_differences"] = dict(differences)
                    results[name] = result
                    print(f"{key} {name} | {len(differences)} legacy strata with differences", flush=True)
            finally:
                store.db.close()
        output[key] = results
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--historical", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="output directory for metrics-3.2a.1.json and .md")
    args = parser.parse_args()
    historical_data = args.historical.read_bytes()
    historical = json.loads(historical_data)
    if historical["schema"] != 1:
        parser.error("supply the preserved schema-1 full.json from 3.2A")
    reinterpretation = {
        key: {
            name: list(from_v1(historical["quality_columns"], result["quality"]["all"]).values())
            for name, result in run["variants"].items()
        }
        for key, run in historical["runs"].items()
    }
    inventory = question_inventory(historical)
    alias_row = dict(zip(COLUMNS, reinterpretation["heldout-5843-3000"]["aliases"]))
    replayed = replay(historical)
    # This specific proof applies to the answerable top-ten positions only.
    assert alias_row["recall_10"] == 1 and alias_row["candidate_positions_10"] == 10 * alias_row["answerable"]
    state = {
        "schema": 1,
        "metric_definition_version": METRIC_VERSION,
        "historical_artifact": {
            "file": args.historical.name,
            "sha256": sha256(historical_data).hexdigest(),
            "input_sha256": historical["inputs_sha256"],
            "metric_definition_version": 1,
        },
        "quality_only_replay": {
            "inputs_sha256": fingerprint(),
            "challenge_sha256": sha256(CHALLENGE.read_bytes()).hexdigest(),
            "python": platform.python_version(),
            "sqlite": sqlite3.sqlite_version,
            "timing_and_resources_measured": False,
            "new_heldout_questions": 0,
        },
        "quality_columns": COLUMNS,
        "selection_columns": SELECTION_COLUMNS,
        "generation": GENERATION,
        "persistent_identity_merges_evaluated": False,
        "principal_fixed_ten_ceiling": {
            "answerable_questions": alias_row["answerable"],
            "relevant_ids": alias_row["relevant_candidate_ids_10"],
            "result_positions": alias_row["candidate_positions_10"],
            "candidate_relevance_ceiling": quotient(
                alias_row["relevant_candidate_ids_10"], alias_row["candidate_positions_10"],
            ),
        },
        "input_provenance": {name: input_provenance(config) for name, config in CONFIGS.items()},
        "diversity": inventory,
        "historical_output_quality_reinterpreted": reinterpretation,
        "replayed_quality": replayed,
    }
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "metrics-3.2a.1.json").write_text(
        json.dumps(state, separators=(",", ":")) + "\n", encoding="utf-8",
    )
    write_corrected_tables(args.output, state)


if __name__ == "__main__":
    main()
