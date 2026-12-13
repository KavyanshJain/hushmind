"""Run model-free Hushmind retrieval experiments with fictional data only."""

import argparse
from collections import Counter, defaultdict
from dataclasses import asdict
import hashlib
import json
import os
from pathlib import Path
import platform
import random
import resource
import sqlite3
import subprocess
import sys
import tempfile
from time import perf_counter, process_time

from dataset import SEEDS, generate, load_challenge, question_diversity, validate
from metrics import COLUMNS, GENERATION, METRIC_VERSION, SELECTION_COLUMNS, dimensions, latencies, selection_dimensions
from retrieval import Store, input_provenance, variants
from report import write_tables


HOME = Path(__file__).resolve().parent
CHALLENGE = HOME / "challenge.json"
CONFIGS = {config.name: config for config in variants()}
BASELINES = (
    "journal_reference", "bm25", "aliases", "structured", "fusion", "temporal", "structured_metadata",
)
WITHOUT_SUPPLIED_FACTS = (
    "bm25", "field_bm25", "normalization", "phrase", "prefix", "recency", "aliases", "lightweight",
)
FULL = (
    ("development", 3091, 300, 0),
    ("validation", 1741, 3000, 0),
    ("heldout", 5843, 300, 0),
    ("heldout", 5843, 3000, 0),
    ("heldout", 5843, 15000, 240),
    ("heldout", 5843, 50000, 240),
    ("heldout", 5843, 100000, 240),
    ("heldout", 9427, 3000, 0),
)
SMOKE = (("preflight", 7619, 300, 36),)


def fingerprint():
    digest = hashlib.sha256()
    for file in sorted([*HOME.glob("*.py"), CHALLENGE]):
        if file.exists():
            digest.update(file.name.encode())
            digest.update(file.read_bytes())
    return digest.hexdigest()


def environment():
    def sysctl(name):
        result = subprocess.run(("/usr/sbin/sysctl", "-n", name), capture_output=True, text=True, check=False)
        return result.stdout.strip() or None

    apple = platform.system() == "Darwin"
    return {
        "platform": platform.platform(), "architecture": platform.machine(),
        "cpu": sysctl("machdep.cpu.brand_string") if apple else platform.processor(),
        "ram_bytes": sysctl("hw.memsize") if apple else None,
        "logical_cores": os.cpu_count(), "python": platform.python_version(), "sqlite": sqlite3.sqlite_version,
        "journal_mode": "WAL", "synchronous": "FULL", "parallel_workers": 1,
    }


def peak_rss():
    value = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return value if platform.system() == "Darwin" else value * 1024


def stable_sample(questions, limit, seed):
    if not limit or limit >= len(questions):
        return questions
    classes = defaultdict(list)
    for question in questions:
        classes[(question.language, question.category)].append(question)
    rng = random.Random(seed + 174)
    for group in classes.values():
        rng.shuffle(group)
    names = sorted(classes)
    rng.shuffle(names)
    result = []
    while len(result) < limit:
        for group in names:
            if classes[group] and len(result) < limit:
                result.append(classes[group].pop())
    return sorted(result, key=lambda question: question.id)


def order_configs(split, state, large):
    if split == "development":
        return ("journal_reference", "exact", "bm25", "fusion", "combined")
    if split in ("preflight", "validation"):
        return CONFIGS
    selection = [*BASELINES, *state["selection"]]
    if not large:
        selection.extend(("normalization", "fusion_diversity", "fusion_graph", "combined"))
    return tuple(dict.fromkeys(selection))


def finalists(metrics):
    # Predeclared screen. Window/identity fields are supplied from the fixture and
    # cannot influence selection. Parameters are frozen before held-out execution.
    eligible = (*WITHOUT_SUPPLIED_FACTS, "structured", "structured_boost", "fusion_raw", "fusion",
                "fusion_diversity", "fusion_graph", "combined_text")
    scored = {}
    for name in eligible:
        rows = metrics[name].get("gated_output_quality", metrics[name]["quality"])
        row = lambda group: dict(zip(COLUMNS, rows[group]))
        total = row("all")
        abstain = total["empty_on_unanswerable"] / max(1, total["unanswerable"])
        mean_quality = 0.5 * (row("en")["evidence_coverage_10"] + row("hi")["evidence_coverage_10"])
        complete = total["multi_complete_10"] / max(1, total["multi_questions"])
        if total["private_results"] or total["known_superseded_correction_hits"]:
            continue
        if total["recall_10"] < 0.50:
            continue
        scored[name] = round(0.75 * mean_quality + 0.15 * complete + 0.10 * abstain, 8)
    ranked = sorted(scored, key=lambda name: (-scored[name], metrics[name]["warm_ms"]["p95"], name))
    strongest_without_facts = next((name for name in ranked if name in WITHOUT_SUPPLIED_FACTS), None)
    selections = ranked[:2]
    if strongest_without_facts and strongest_without_facts not in selections:
        selections.append(strongest_without_facts)
    elif len(ranked) > 2:
        selections.append(ranked[2])
    return selections, scored


def benchmark_queries(store, config, corpus, questions):
    for question in questions[:5]:
        store.query(question, config)
    rankings, returned_rankings = [], []
    times = []
    cpu_start = process_time()
    wall_start = perf_counter()
    for question in questions:
        begin = perf_counter()
        candidates, returned = store.query(question, config, include_candidates=True)
        times.append((perf_counter() - begin) * 1000)
        rankings.append(candidates)
        returned_rankings.append(returned)
    wall_ms = (perf_counter() - wall_start) * 1000
    cpu_ms = (process_time() - cpu_start) * 1000

    opened = store.db
    first_query, connects = [], []
    try:
        for question in stable_sample(questions, 12, 2142):
            begin = perf_counter()
            store.db = sqlite3.connect(str(store.path))
            connects.append((perf_counter() - begin) * 1000)
            try:
                begin = perf_counter()
                store.query(question, config)
                first_query.append((perf_counter() - begin) * 1000)
            finally:
                store.db.close()
    finally:
        store.db = opened
    result = {
        **score_rankings(corpus, questions, config, rankings, returned_rankings),
        "warm_ms": latencies(times),
        "new_connection_first_query_ms": latencies(first_query), "connection_open_ms": latencies(connects),
        "cpu_ms": round(cpu_ms, 5), "wall_ms": round(wall_ms, 5),
        "cpu_percent_of_one_core": round(100 * cpu_ms / wall_ms, 2),
    }
    return result


def score_rankings(corpus, questions, config, rankings, returned_rankings):
    result = {
        "quality": dimensions(corpus, rankings, questions),
        "selection_method": "legacy_overlap_gate_then_top_10" if config.abstain else "pass_through_top_10",
        "selection_quality": selection_dimensions(
            corpus, [ranking[:10] for ranking in rankings], [ranking[:10] for ranking in returned_rankings], questions,
        ),
    }
    if config.abstain:
        result["gated_output_quality"] = dimensions(corpus, returned_rankings, questions)
    return result


def run_dataset(split, seed, size, budget, corpus, workdir, state):
    validate(corpus)
    assert seed is None or SEEDS[seed] == split
    sampled = stable_sample(corpus.questions, budget, seed or 0)
    configs = order_configs(split, state, size >= 15000)
    key = f"{split}-{seed}-{size}" if seed else "challenge"
    print(f"{key} | entries={size:,} | questions={len(sampled):,}/{len(corpus.questions):,} | variants={len(configs)}",
          flush=True)
    with tempfile.TemporaryDirectory(dir=workdir, prefix="fictional-memory-") as directory:
        path = Path(directory) / "fixture.sqlite3"
        start = perf_counter()
        cpu_started = process_time()
        store = Store(path, corpus)
        index_build_ms = (perf_counter() - start) * 1000
        index_cpu_ms = (process_time() - cpu_started) * 1000
        try:
            index_bytes = path.stat().st_size
            components = store.index_sizes()
            lifecycle = store.incremental_checks()
            tested = {}
            for name in configs:
                tested[name] = benchmark_queries(store, CONFIGS[name], corpus, sampled)
                print(f"  {name} | warm p95 {tested[name]['warm_ms']['p95']:.3f} ms", flush=True)
        finally:
            store.db.close()

    return key, {
        "split": split, "seed": seed, "entries": size, "active_entries": len(store.active),
        "generated_questions": len(corpus.questions), "sampled_questions": len(sampled),
        "questions_by_language": dict(Counter(question.language for question in sampled)),
        "generated_by_category": dict(Counter(question.category for question in corpus.questions)),
        "distinct_labelled_facts": corpus.facts, "distinct_background_facts": corpus.background_facts,
        "diversity": question_diversity(corpus.questions, corpus.origin),
        "sampled_diversity": question_diversity(sampled, corpus.origin),
        "minimum_date": min(entry.date for entry in corpus.entries),
        "maximum_date": max(entry.date for entry in corpus.entries),
        "database_and_indexes_bytes": index_bytes, "index_component_bytes": components,
        "index_wall_ms": round(index_build_ms, 5), "index_cpu_ms": round(index_cpu_ms, 5),
        "creation_ms": store.index_cost, "lifecycle_checks": lifecycle, "process_peak_rss_bytes": peak_rss(),
        "variants": tested,
    }


def save(output, state):
    temporary = output.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(state, sort_keys=False, separators=(",", ":")) + "\n", encoding="utf-8")
    temporary.replace(output)
    write_tables(output.parent, state)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", choices=("smoke", "full"), default="smoke")
    parser.add_argument("--output", type=Path, required=True, help="directory for aggregate reports and temporary data")
    parser.add_argument("--resume", action="store_true", help="continue a checkpoint with identical inputs and environment")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    output = args.output / f"{args.profile}.json"
    state = {
        "schema": 2, "metric_definition_version": METRIC_VERSION, "profile": args.profile,
        "inputs_sha256": fingerprint(), "environment": environment(),
        "quality_columns": COLUMNS, "selection_columns": SELECTION_COLUMNS, "generation": GENERATION,
        "configuration": {name: asdict(config) for name, config in CONFIGS.items()},
        "input_provenance": {name: input_provenance(config) for name, config in CONFIGS.items()},
        "selection": [], "validation_scores": {}, "runs": {},
    }
    if args.resume:
        previous = json.loads(output.read_text(encoding="utf-8"))
        identity = ("schema", "profile", "inputs_sha256", "environment")
        if any(previous[key] != state[key] for key in identity):
            parser.error("checkpoint source, configuration or environment changed")
        state = previous
    elif output.exists():
        parser.error(f"{output} already exists. Use --resume or a fresh output directory")
    plan = SMOKE if args.profile == "smoke" else FULL
    for split, seed, size, budget in plan:
        if f"{split}-{seed}-{size}" in state["runs"]:
            continue
        key, result = run_dataset(split, seed, size, budget, generate(seed, size), args.output, state)
        state["runs"][key] = result
        if split == "validation":
            state["selection"], state["validation_scores"] = finalists(result["variants"])
        save(output, state)
    if args.profile == "full" and CHALLENGE.exists() and "challenge" not in state["runs"]:
        corpus = load_challenge(CHALLENGE)
        key, result = run_dataset("challenge", None, len(corpus.entries), 0, corpus, args.output, state)
        state["runs"][key] = result
        save(output, state)
    print(f"Saved {output}", flush=True)


if __name__ == "__main__":
    sys.dont_write_bytecode = True
    main()
