"""Render readable comparisons from aggregate-only benchmark results."""

from html import escape


def percent(value):
    return f"{100 * value:.1f}%" if value is not None else "—"


def part(numerator, denominator):
    return f"{numerator}/{denominator}" if denominator else "—"


def group_detail(run, name, group, columns):
    return dict(zip(columns, run["variants"][name]["quality"].get(group, [])))


def retrieval_header(timing=False):
    header = ("| Variant | Additional fixture inputs | R@1/5/10/20 | P@1/5/10/20 | MRR / nDCG@10 | "
              "Groups@10 | Complete multi@10 | Returned relevance@10 | Obsolete / wrong-person hits | "
              "Nonempty on unanswerable | Private / superseded hits |")
    alignment = "|:---|:---|:---|:---|:---|---:|---:|---:|---:|---:|---:|"
    if timing:
        header += " Warm p95 / p99 ms | CPU ms |"
        alignment += "---:|---:|"
    return [header, alignment]


def display(value):
    return str(value) if value is not None else "—"


def retrieval_row(name, row, provenance, timing=None):
    supplied = ", ".join(label.replace("_", " ") for label in provenance["additional_fixture_supplied_inputs"])
    recall = " / ".join(percent(row[f"recall_{cutoff}"]) for cutoff in (1, 5, 10, 20))
    precision = " / ".join(percent(row[f"precision_{cutoff}"]) for cutoff in (1, 5, 10, 20))
    rank = " / ".join(f"{row[key]:.3f}" if row[key] is not None else "—" for key in ("mrr", "ndcg_10"))
    candidates = part(row["relevant_candidate_ids_10"], row["candidate_positions_10"])
    distractors = " / ".join(display(row[key]) for key in ("obsolete_evidence_hits", "wrong_person_evidence_hits"))
    invalidated = f"{row['private_results']} / {display(row['superseded_results'])}"
    result = (f"| {name} | {supplied or '—'} | {recall} | {precision} | {rank} | "
              f"{percent(row['evidence_coverage_10'])} | {part(row['multi_complete_10'], row['multi_questions'])} | "
              f"{percent(row['candidate_relevance_10'])} ({candidates}) | {distractors} | "
              f"{part(row['unanswerable_nonempty'], row['unanswerable'])} | {invalidated} |")
    if timing:
        warm = timing["warm_ms"]
        result += f" {warm['p95']:.3f} / {warm['p99']:.3f} | {timing['cpu_ms']:.1f} |"
    return result


def selection_header():
    return [
        "| Variant | Selection | Context precision | Context recall | Relevant IDs retained | Irrelevant positions "
        "| Sufficient / answerable | Nonempty context | Empty on unanswerable |",
        "|:---|:---|---:|---:|---:|---:|---:|---:|---:|",
    ]


def selection_row(name, method, row):
    method = "Overlap gate" if method == "legacy_overlap_gate_then_top_10" else "Top-ten pass-through"
    return (f"| {name} | {method} | {percent(row['selected_context_precision'])} | "
            f"{percent(row['selected_context_recall'])} | {part(row['selected_relevant_ids'], row['candidate_relevant_ids'])} | "
            f"{row['selected_irrelevant_positions']} | {part(row['evidence_sufficient'], row['answerable'])} | "
            f"{part(row['nonempty_context'], row['questions'])} | "
            f"{part(row['empty_on_unanswerable'], row['unanswerable'])} |")


def write_tables(directory, state):
    stem = state["profile"]
    columns = state["quality_columns"]
    selection_columns = state["selection_columns"]
    provenance = state["input_provenance"]
    lines = [
        "# Fictional memory retrieval comparisons", "",
        f"Metric definition version {state['metric_definition_version']}. These standalone Python and SQLite "
        "runs measure candidate retrieval and an offline top-ten context probe. Warm timing includes retrieval and "
        "the overlap gate when configured. Fresh connections share the operating system cache.", "",
        "All arms rank fixture-prefiltered evidence. Additional fixture inputs are tracked per arm. "
        "The candidate table shows rankings before the overlap gate. The selection table shows passage IDs after "
        "the gate or top-ten pass-through. Claim-level answer generation is unevaluated.", "",
        "**Validation finalists** " + (", ".join(state["selection"]) or "pending"), "",
    ]
    for key, run in state["runs"].items():
        lines.extend([f"## {key}", "",
            f"{run['entries']:,} entries, {run['sampled_questions']:,} ranked questions, "
            f"{run['diversity']['unique_question_ids']:,} available question IDs, "
            f"{run['distinct_labelled_facts']:,} distinct supplied labels, {run['index_wall_ms']:.1f} ms index build, "
            f"{run['database_and_indexes_bytes'] / 2**20:.2f} MiB.", "",
            *retrieval_header(timing=True),
        ])
        for name, variant in run["variants"].items():
            row = group_detail(run, name, "all", columns)
            lines.append(retrieval_row(name, row, provenance[name], variant))
        lines.extend(["", *selection_header()])
        for name, variant in run["variants"].items():
            row = dict(zip(selection_columns, variant["selection_quality"]["all"]))
            lines.append(selection_row(name, variant["selection_method"], row))
        lines.extend(["", f"Process high-water RSS {run['process_peak_rss_bytes'] / 2**20:.1f} MiB. "
                      f"Incremental append / correction / forgetting "
                      f"{run['lifecycle_checks']['append_ms']:.3f} / {run['lifecycle_checks']['correction_ms']:.3f} / "
                      f"{run['lifecycle_checks']['forget_ms']:.3f} ms.", ""])
    (directory / f"{stem}-comparison.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    heldout = max((run for run in state["runs"].values() if run["split"] == "heldout"),
                  key=lambda run: run["entries"], default=None)
    if heldout:
        write_chart(directory / f"{stem}-heldout.svg", heldout, columns)


def write_corrected_tables(directory, state):
    columns = state["quality_columns"]
    selection_columns = state["selection_columns"]
    provenance = state["input_provenance"]
    principal = "heldout-5843-3000"
    ceiling = state["principal_fixed_ten_ceiling"]
    inventory = state["diversity"]
    generated = inventory["generated"]
    independent = inventory["independently_authored"]
    lines = [
        "# 3.2A.1 corrected memory evaluation", "",
        "Metric definition version 2. The [3.2A aggregate](full.json), [comparison](full-comparison.md) and "
        "[benchmark interpretation](memory-3.2a.md) remain the historical record. The [machine-readable correction]"
        "(metrics-3.2a.1.json) includes all compatible overall rows, old-to-new replay comparisons by stratum, "
        "fixture counts and per-arm input provenance. See the [evaluation method](../memory-evaluation.md) for "
        "formulas and reproducibility.", "",
        "## Read the historical measurements under the corrected definitions", "",
        f"Aliases retrieved {ceiling['relevant_ids']:,} relevant IDs in "
        f"{ceiling['result_positions']:,} positions across {ceiling['answerable_questions']:,} answerable questions "
        f"with 100% Recall@10. With ten positions filled per question and these gold labels, "
        f"{percent(ceiling['candidate_relevance_ceiling'])} is the ceiling on returned candidate relevance@10. "
        "The 98% claim-attribution target applies to future generated claims. No claim generation, factual support "
        "or citation accuracy was tested.", "",
        "The rows below preserve the historic output stage, including the overlap gate where configured. Dashes in "
        "the obsolete, wrong-person and superseded columns mark diagnostic counts the stored aggregates cannot "
        "recover. The historical current-preference count combined two types of active distractors. An identity "
        "distractor is a ranking result. Persistent identity merging was outside this experiment.", "",
        *retrieval_header(),
    ]
    for name, row in state["historical_output_quality_reinterpreted"][principal].items():
        lines.append(retrieval_row(name, dict(zip(columns, row)), provenance[name]))

    lines.extend(["", "## Quality-only replays", "",
        "The unchanged principal fixture and independent challenge were replayed for representative variants. "
        "The candidate table scores pre-gate rankings. The selection table uses the first ten candidates as the "
        "budget and measures top-ten pass-through or the existing query-level overlap gate. The probe does not "
        "perform passage selection within a surviving list. All arms use fixture-labelled visibility and "
        "supersession. Additional corpus and query inputs are listed per variant.", ""])
    for key, variants in state["replayed_quality"].items():
        heading = "Principal held-out · seed 5843 · 3,000 entries" if key == principal else "Independent challenge"
        lines.extend([f"### {heading}", "", *retrieval_header()])
        all_match = all(not result["legacy_aggregate_differences"] for result in variants.values())
        for name, result in variants.items():
            row = dict(zip(columns, result["quality"]["all"]))
            lines.append(retrieval_row(name, row, provenance[name]))
        lines.extend(["", *selection_header()])
        for name, result in variants.items():
            row = dict(zip(selection_columns, result["selection_quality"]["all"]))
            lines.append(selection_row(name, result["selection_method"], row))
        if all_match:
            lines.extend(["", "Every comparable stratum reproduced the stored quality metrics at the historical "
                               "output stage, including after the gate where configured.", ""])
        else:
            lines.extend(["", "The machine-readable result records differences from the preserved output stage.", ""])

    lines.extend([
        "## Diversity and interpretation", "",
        f"The generated schedule supplies {generated['unique_question_ids']:,} distinct IDs and "
        f"{generated['distinct_exact_question_texts']:,} exact question texts across "
        f"{generated['generated_scenario_instances']:,} instantiated stories, one underlying story family, "
        f"{len(generated['generated_context_variations'])} themed context variations and "
        f"{generated['generated_template_slots']} style, language and question-slot combinations. "
        f"The challenge contributes {independent['independently_authored_questions']} independently authored "
        "questions, with story-family labels unspecified. Exact-text counts do not measure semantic independence.", "",
        f"Across the full historical schedule, {inventory['repeated_question_run_instances']:,} "
        f"question executions repeat an ID ranked in an earlier run. "
        f"{inventory['distinct_executed_question_ids']:,} distinct IDs were actually ranked, including the challenge. "
        "At 15,000, 50,000 and 100,000 entries the same stratified 240-question sample measures the effect of "
        "adding distractor entries. The replay added zero held-out questions.", "",
        "Privacy and supersession outcomes measure the supplied visibility filter. Obsolete and wrong-person "
        "outcomes count explicitly labelled distractors and are not exhaustive. An unanswerable prompt can receive "
        "a nonempty ranking or context without a generated answer. Selected context sufficiency is gold-group "
        "coverage. Claim-level accuracy, meaningful abstention by a reader, and end-to-end retrieval using "
        "automatically extracted metadata remain unevaluated.", "",
    ])
    (directory / "metrics-3.2a.1.md").write_text("\n".join(lines), encoding="utf-8")


def write_chart(path, run, columns):
    variants = [(name, group_detail(run, name, "all", columns)["evidence_coverage_10"],
                 result["warm_ms"]["p95"]) for name, result in run["variants"].items()]
    maximum = max(time for _, _, time in variants)
    width, height = 820, 116 + 28 * len(variants)
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" role="img" aria-labelledby="title description">',
        f'<title id="title">Fictional held-out retrieval at {run["entries"]:,} entries</title>',
        '<desc id="description">Evidence coverage at ten results and warm 95th-percentile query time by variant. The two columns have separate scales.</desc>',
        '<rect width="100%" height="100%" fill="#fff"/>',
        f'<text x="22" y="34" font-family="system-ui,sans-serif" font-size="22" fill="#17242b">Held-out retrieval · {run["entries"]:,} entries</text>',
        f'<text x="22" y="56" font-family="system-ui,sans-serif" font-size="13" fill="#263945">{run["sampled_questions"]:,} fictional queries</text>',
        '<text x="212" y="83" font-family="system-ui,sans-serif" font-size="14" fill="#17242b">Evidence coverage@10</text>',
        '<text x="503" y="83" font-family="system-ui,sans-serif" font-size="14" fill="#17242b">Warm p95 latency</text>',
    ]
    for index, (name, score, p95) in enumerate(variants):
        y = 99 + index * 28
        parts.extend([
            f'<text x="22" y="{y + 13}" font-family="system-ui,sans-serif" font-size="13" fill="#17242b">{escape(name)}</text>',
            f'<rect x="212" y="{y}" width="{220 * (score or 0):.2f}" height="17" fill="#376fa1"/>',
            f'<text x="438" y="{y + 13}" font-family="system-ui,sans-serif" font-size="13" fill="#17242b">{percent(score)}</text>',
            f'<rect x="503" y="{y}" width="{218 * p95 / max(maximum, 0.00001):.2f}" height="17" fill="#56763d"/>',
            f'<text x="727" y="{y + 13}" font-family="system-ui,sans-serif" font-size="13" fill="#17242b">{p95:.2f} ms</text>',
        ])
    parts.append("</svg>")
    path.write_text("\n".join(parts) + "\n", encoding="utf-8")
