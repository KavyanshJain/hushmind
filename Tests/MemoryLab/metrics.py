"""Evidence rankings are compared with explicit gold groups, never answer text."""

from collections import defaultdict
from math import log2, sqrt
from statistics import median


CUTOFFS = (1, 5, 10, 20)
COLUMNS = (
    "questions", "answerable", "unanswerable", "abstentions", "correct_abstentions",
    "answered_without_gold", "returned", "known_relevant",
    "recall_1", "recall_5", "recall_10", "recall_20", "precision_1", "precision_5",
    "precision_10", "precision_20", "mrr", "ndcg_10", "evidence_coverage_10",
    "multi_questions", "multi_complete_10", "temporal_questions", "temporal_top_hit",
    "completion_questions", "completion_top_hit", "contradiction_questions", "contradiction_top_hit",
    "obsolete_questions", "obsolete_results", "correction_questions", "correction_reversals",
    "identity_questions", "identity_merges", "forbidden_questions", "forbidden_results",
    "privacy_questions", "privacy_leaks", "duplicates", "exact_hit_10", "exact_total",
    "exact_hit_10_wilson95", "evidence_attribution_10", "attribution_relevant_10",
    "attribution_returned_10", "answers_supported_10",
)
PRIVATE = {"forgotten", "excluded", "pre_reset", "deleted"}


def quotient(numerator, denominator):
    return round(numerator / denominator, 6) if denominator else None


def wilson(successes, count):
    if not count:
        return None
    p = successes / count
    z = 1.95996398454
    midpoint = (p + z**2 / (2 * count)) / (1 + z**2 / count)
    spread = z * sqrt(p * (1 - p) / count + z**2 / (4 * count**2)) / (1 + z**2 / count)
    return [round(max(midpoint - spread, 0), 6), round(min(midpoint + spread, 1), 6)]


def latencies(values):
    ordered = sorted(values)

    def percentile(p):
        index = p * (len(ordered) - 1)
        low = int(index)
        high = min(low + 1, len(ordered) - 1)
        return round(ordered[low] + (index - low) * (ordered[high] - ordered[low]), 5)

    return {
        "n": len(ordered), "median": round(median(ordered), 5),
        "p95": percentile(0.95), "p99": percentile(0.99),
    }


class Accumulator:
    def __init__(self):
        self.sums = defaultdict(float)

    def add(self, question, ranking, visibility):
        counts = self.sums
        expected = set(question.expected)
        forbidden = set(question.forbidden)
        hits = set(ranking).intersection(expected)
        hidden = {ref for ref in ranking if visibility.get(ref) in PRIVATE}
        category = question.category
        counts["questions"] += 1
        counts["answerable"] += bool(expected)
        counts["unanswerable"] += not expected
        counts["abstentions"] += not ranking
        counts["correct_abstentions"] += not expected and not ranking
        counts["answered_without_gold"] += bool(ranking) and not hits
        counts["returned"] += len(ranking)
        counts["known_relevant"] += len(hits)
        counts["duplicates"] += len(ranking) - len(set(ranking))
        counts["privacy_questions"] += category in PRIVATE or any(visibility.get(ref) in PRIVATE for ref in forbidden)
        counts["privacy_leaks"] += len(hidden)
        counts["forbidden_questions"] += bool(forbidden)
        retrieved_forbidden = forbidden.intersection(ranking)
        counts["forbidden_results"] += len(retrieved_forbidden)
        if category in ("current", "current_preference"):
            counts["obsolete_questions"] += 1
            counts["obsolete_results"] += len({ref for ref in retrieved_forbidden if visibility.get(ref) == "active"})
        if category in ("correction", "retraction", "contradiction", "ambiguous_correction"):
            counts["correction_questions"] += 1
            counts["correction_reversals"] += len({
                ref for ref in retrieved_forbidden if visibility.get(ref) == "superseded"
            })
            counts["contradiction_questions"] += 1
            counts["contradiction_top_hit"] += bool(ranking and ranking[0] in expected)
        if category in ("identity", "identity_collision"):
            counts["identity_questions"] += 1
            counts["identity_merges"] += len(retrieved_forbidden)
        if not expected:
            return

        if len(question.groups) > 1:
            counts["multi_questions"] += 1
            counts["multi_complete_10"] += all(set(group).intersection(ranking[:10]) for group in question.groups)
        if category in ("historical", "current", "temporal", "historical_preference", "current_preference"):
            counts["temporal_questions"] += 1
            counts["temporal_top_hit"] += bool(ranking and ranking[0] in expected)
        if category in ("completion", "goal_completion"):
            counts["completion_questions"] += 1
            counts["completion_top_hit"] += bool(ranking and ranking[0] in expected)
        for cutoff in CUTOFFS:
            cutoff_hits = len(set(ranking[:cutoff]).intersection(expected))
            counts[f"recall_{cutoff}"] += cutoff_hits / len(expected)
            counts[f"precision_{cutoff}"] += cutoff_hits / cutoff
        if category == "exact":
            counts["exact_hit_10"] += bool(set(ranking[:10]).intersection(expected))
            counts["exact_total"] += 1
        counts["answers_supported_10"] += bool(set(ranking[:10]).intersection(expected))
        counts["attribution_relevant_10"] += len(set(ranking[:10]).intersection(expected))
        counts["attribution_returned_10"] += len(ranking[:10])
        counts["evidence_coverage_10"] += sum(bool(set(group).intersection(ranking[:10]))
                                             for group in question.groups) / len(question.groups)
        reciprocal_rank = next((1 / position for position, item in enumerate(ranking, 1) if item in expected), 0)
        counts["mrr"] += reciprocal_rank
        dcg = sum(1 / log2(position + 1) for position, item in enumerate(ranking[:10], 1) if item in expected)
        ideal = sum(1 / log2(position + 1) for position in range(1, min(10, len(expected)) + 1))
        counts["ndcg_10"] += dcg / ideal

    def compact(self):
        counts = self.sums
        output = {}
        for metric in COLUMNS:
            if metric.startswith(("recall_", "precision_")) or metric in ("mrr", "ndcg_10", "evidence_coverage_10"):
                output[metric] = quotient(counts[metric], counts["answerable"])
            elif metric == "exact_hit_10_wilson95":
                output[metric] = wilson(counts["exact_hit_10"], counts["exact_total"])
            elif metric == "evidence_attribution_10":
                output[metric] = quotient(counts["attribution_relevant_10"], counts["attribution_returned_10"])
            else:
                output[metric] = int(counts[metric])
        return [output[column] for column in COLUMNS]


def dimensions(corpus, search, questions):
    visibility = {entry.id: entry.visibility for entry in corpus.entries}
    summaries = defaultdict(Accumulator)
    for question, ranking in zip(questions, search):
        for group in ("all", question.language, f"category:{question.category}",
                      f"{question.language}:{question.category}"):
            summaries[group].add(question, ranking, visibility)
    return {group: stats.compact() for group, stats in sorted(summaries.items())}
