"""Render readable comparisons from aggregate-only benchmark results."""

from html import escape


def percent(value):
    return f"{100 * value:.1f}%" if value is not None else "—"


def part(numerator, denominator):
    return f"{numerator}/{denominator}" if denominator else "—"


def group_detail(run, name, group, columns):
    return dict(zip(columns, run["variants"][name]["quality"].get(group, [])))


def write_tables(directory, state):
    stem = state["profile"]
    columns = state["quality_columns"]
    lines = [
        "# Fictional memory retrieval comparisons", "",
        "These are standalone model-free Python and SQLite measurements. Timing includes retrieval, "
        "ranking and passage IDs. Fresh connections share the operating system cache.", "",
        "Date window and metadata variants receive fixture-supplied query fields. Structured retrieval "
        "uses supplied benchmark facts even when it accepts only query text.", "",
        "**Validation finalists** " + (", ".join(state["selection"]) or "pending"), "",
    ]
    for key, run in state["runs"].items():
        lines.extend([f"## {key}", "",
            f"{run['entries']:,} entries, {run['sampled_questions']:,} ranked questions, "
            f"{run['generated_questions']:,} authored questions, {run['distinct_labelled_facts']:,} "
            f"distinct supplied labels, {run['index_wall_ms']:.1f} ms index build, "
            f"{run['database_and_indexes_bytes'] / 2**20:.2f} MiB.", "",
            "| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |",
            "|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|",
        ])
        for name, variant in run["variants"].items():
            total = group_detail(run, name, "all", columns)
            en = group_detail(run, name, "en", columns).get("evidence_coverage_10")
            hi = group_detail(run, name, "hi", columns).get("evidence_coverage_10")
            timing = variant["warm_ms"]
            config = state["configuration"][name]
            input_type = "Query + fields" if config["window"] or config["metadata"] else "Query text"
            lines.append(f"| {name} | {input_type} | {percent(total['recall_10'])} | {percent(en)} / "
                         f"{percent(hi)} | {part(total['exact_hit_10'], total['exact_total'])} | "
                         f"{part(total['multi_complete_10'], total['multi_questions'])} | "
                         f"{part(total['correct_abstentions'], total['unanswerable'])} | "
                         f"{total['privacy_leaks']} | {timing['p95']:.3f} / {timing['p99']:.3f} | "
                         f"{variant['cpu_ms']:.1f} |")
        lines.extend(["", f"Process high-water RSS {run['process_peak_rss_bytes'] / 2**20:.1f} MiB. "
                      f"Incremental append / correction / forgetting "
                      f"{run['lifecycle_checks']['append_ms']:.3f} / {run['lifecycle_checks']['correction_ms']:.3f} / "
                      f"{run['lifecycle_checks']['forget_ms']:.3f} ms.", ""])
    (directory / f"{stem}-comparison.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    heldout = max((run for run in state["runs"].values() if run["split"] == "heldout"),
                  key=lambda run: run["entries"], default=None)
    if heldout:
        write_chart(directory / f"{stem}-heldout.svg", heldout, columns)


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
