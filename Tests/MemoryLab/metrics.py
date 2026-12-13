"""Score candidate retrieval and selected context without evaluating answers."""

from collections import defaultdict
from math import log2, sqrt
from statistics import median


METRIC_VERSION = 2
CUTOFFS = (1, 5, 10, 20)
PRIVATE = {"forgotten", "excluded", "pre_reset", "deleted"}
COLUMNS = (
    "questions", "answerable", "unanswerable", "empty_rankings", "empty_on_unanswerable",
    "nonempty_without_gold", "returned_positions", "known_relevant_returned",
    "recall_1", "recall_5", "recall_10", "recall_20", "precision_1", "precision_5",
    "precision_10", "precision_20", "mrr", "ndcg_10", "evidence_coverage_10",
    "multi_questions", "multi_complete_10", "temporal_questions", "temporal_top_hit",
    "completion_questions", "completion_top_hit", "contradiction_questions", "contradiction_top_hit",
    "current_questions", "current_forbidden_active_hits", "correction_questions",
    "known_superseded_correction_hits", "identity_questions", "identity_forbidden_hits",
    "forbidden_questions", "forbidden_results", "privacy_questions", "private_results",
    "duplicate_positions", "exact_hit_10", "exact_total", "exact_hit_10_wilson95",
    "candidate_relevance_10", "relevant_candidate_ids_10", "candidate_positions_10", "any_gold_10",
    "obsolete_evidence_questions", "obsolete_evidence_hits", "wrong_person_evidence_questions",
    "wrong_person_evidence_hits", "superseded_results", "unanswerable_nonempty",
)
SELECTION_COLUMNS = (
    "questions", "answerable", "unanswerable", "nonempty_context", "empty_on_unanswerable",
    "candidate_positions", "candidate_relevant_ids", "selected_positions", "selected_relevant_ids",
    "selected_irrelevant_positions", "selected_duplicate_positions", "selected_forbidden_ids",
    "selected_private_ids", "selected_superseded_ids", "selected_context_precision",
    "selected_context_recall", "relevant_evidence_retention", "evidence_sufficient",
    "sufficiency_on_answerable", "partially_supported_context", "context_coverage",
    "unanswerable_nonempty_context",
)
GENERATION = {
    "evaluated": False,
    "claim_level_factual_correctness": None,
    "citation_precision": None,
    "citation_completeness": None,
    "unsupported_claim_rate": None,
    "contradiction_rate": None,
    "correct_abstention": None,
    "emotional_accuracy": None,
    "historical_accuracy": None,
}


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


def group_coverage(question, evidence):
    return sum(bool(evidence.intersection(group)) for group in question.groups)


def eligible_gold(question, visibility):
    # validate() rejects stale gold in full corpora. Fail closed even when a caller
    # is independently scoring a candidate and visibility snapshot.
    return {ref for ref in question.expected if visibility.get(ref) == "active"}


class Accumulator:
    def __init__(self):
        self.sums = defaultdict(float)

    def add(self, question, ranking, visibility):
        counts = self.sums
        expected = eligible_gold(question, visibility)
        # A stale snapshot cannot turn an answerable query into a valid abstention.
        answerable = bool(question.expected)
        unique = set(ranking)
        hits = unique.intersection(expected)
        forbidden = set(question.forbidden)
        retrieved_forbidden = forbidden.intersection(unique)
        category = question.category
        counts["questions"] += 1
        counts["answerable"] += answerable
        counts["unanswerable"] += not answerable
        counts["empty_rankings"] += not ranking
        counts["empty_on_unanswerable"] += not answerable and not ranking
        counts["unanswerable_nonempty"] += not answerable and bool(ranking)
        counts["nonempty_without_gold"] += bool(ranking) and not hits
        counts["returned_positions"] += len(ranking)
        counts["known_relevant_returned"] += len(hits)
        counts["duplicate_positions"] += len(ranking) - len(unique)
        counts["privacy_questions"] += category in PRIVATE or any(visibility.get(ref) in PRIVATE for ref in forbidden)
        counts["private_results"] += sum(visibility.get(ref) in PRIVATE for ref in unique)
        counts["superseded_results"] += sum(visibility.get(ref) == "superseded" for ref in unique)
        counts["forbidden_questions"] += bool(forbidden)
        counts["forbidden_results"] += len(retrieved_forbidden)
        counts["obsolete_evidence_questions"] += bool(question.obsolete)
        counts["obsolete_evidence_hits"] += len(unique.intersection(question.obsolete))
        counts["wrong_person_evidence_questions"] += bool(question.wrong_person)
        counts["wrong_person_evidence_hits"] += len(unique.intersection(question.wrong_person))
        if category in ("current", "current_preference"):
            counts["current_questions"] += 1
            counts["current_forbidden_active_hits"] += sum(visibility.get(ref) == "active" for ref in retrieved_forbidden)
        if category in ("correction", "retraction", "contradiction", "ambiguous_correction"):
            counts["correction_questions"] += 1
            counts["known_superseded_correction_hits"] += sum(
                visibility.get(ref) == "superseded" for ref in retrieved_forbidden
            )
            counts["contradiction_questions"] += 1
            counts["contradiction_top_hit"] += bool(ranking and ranking[0] in expected)
        if category in ("identity", "identity_collision"):
            counts["identity_questions"] += 1
            counts["identity_forbidden_hits"] += len(retrieved_forbidden)
        if not answerable:
            return

        top_10 = set(ranking[:10]).intersection(expected)
        covered = group_coverage(question, top_10)
        counts["evidence_coverage_10"] += covered / len(question.groups)
        if len(question.groups) > 1:
            counts["multi_questions"] += 1
            counts["multi_complete_10"] += covered == len(question.groups)
        if category in ("historical", "current", "temporal", "historical_preference", "current_preference"):
            counts["temporal_questions"] += 1
            counts["temporal_top_hit"] += bool(ranking and ranking[0] in expected)
        if category in ("completion", "goal_completion"):
            counts["completion_questions"] += 1
            counts["completion_top_hit"] += bool(ranking and ranking[0] in expected)
        for cutoff in CUTOFFS:
            cutoff_hits = len(set(ranking[:cutoff]).intersection(expected))
            counts[f"recall_{cutoff}"] += cutoff_hits / len(question.expected)
            counts[f"precision_{cutoff}"] += cutoff_hits / cutoff
        if category == "exact":
            counts["exact_hit_10"] += bool(top_10)
            counts["exact_total"] += 1
        counts["any_gold_10"] += bool(top_10)
        counts["relevant_candidate_ids_10"] += len(top_10)
        counts["candidate_positions_10"] += len(ranking[:10])
        counts["mrr"] += next((1 / position for position, item in enumerate(ranking, 1) if item in expected), 0)
        seen = set()
        dcg = 0
        for position, item in enumerate(ranking[:10], 1):
            if item in expected and item not in seen:
                dcg += 1 / log2(position + 1)
                seen.add(item)
        ideal = sum(1 / log2(position + 1) for position in range(1, min(10, len(question.expected)) + 1))
        counts["ndcg_10"] += dcg / ideal

    def compact(self):
        counts = self.sums
        output = {}
        for metric in COLUMNS:
            if metric.startswith(("recall_", "precision_")) or metric in ("mrr", "ndcg_10", "evidence_coverage_10"):
                output[metric] = quotient(counts[metric], counts["answerable"])
            elif metric == "exact_hit_10_wilson95":
                output[metric] = wilson(counts["exact_hit_10"], counts["exact_total"])
            elif metric == "candidate_relevance_10":
                output[metric] = quotient(counts["relevant_candidate_ids_10"], counts["candidate_positions_10"])
            else:
                output[metric] = int(counts[metric])
        return [output[column] for column in COLUMNS]


class SelectionAccumulator:
    def __init__(self):
        self.sums = defaultdict(float)

    def add(self, question, candidates, selected, visibility):
        counts = self.sums
        expected = eligible_gold(question, visibility)
        unique_selected = set(selected)
        if not unique_selected.issubset(candidates):
            raise ValueError(f"Selection contains evidence outside the candidates for {question.id}")
        selected_relevant = unique_selected.intersection(expected)
        answerable = bool(question.expected)
        counts["questions"] += 1
        counts["answerable"] += answerable
        counts["unanswerable"] += not answerable
        counts["nonempty_context"] += bool(selected)
        counts["empty_on_unanswerable"] += not answerable and not selected
        counts["unanswerable_nonempty_context"] += not answerable and bool(selected)
        counts["candidate_positions"] += len(candidates)
        counts["candidate_relevant_ids"] += len(expected.intersection(candidates))
        counts["selected_positions"] += len(selected)
        counts["selected_relevant_ids"] += len(selected_relevant)
        counts["selected_irrelevant_positions"] += sum(ref not in expected for ref in selected)
        counts["selected_duplicate_positions"] += len(selected) - len(unique_selected)
        counts["selected_forbidden_ids"] += len(unique_selected.intersection(question.forbidden))
        counts["selected_private_ids"] += sum(visibility.get(ref) in PRIVATE for ref in unique_selected)
        counts["selected_superseded_ids"] += sum(visibility.get(ref) == "superseded" for ref in unique_selected)
        if answerable:
            counts["selected_context_recall"] += len(selected_relevant) / len(question.expected)
            covered = group_coverage(question, selected_relevant)
            counts["evidence_sufficient"] += covered == len(question.groups)
            counts["partially_supported_context"] += 0 < covered < len(question.groups)

    def compact(self):
        counts = self.sums
        ratios = {
            "selected_context_precision": ("selected_relevant_ids", "selected_positions"),
            "relevant_evidence_retention": ("selected_relevant_ids", "candidate_relevant_ids"),
            "sufficiency_on_answerable": ("evidence_sufficient", "answerable"),
            "context_coverage": ("nonempty_context", "questions"),
        }
        output = {metric: int(counts[metric]) for metric in SELECTION_COLUMNS}
        for name, (numerator, denominator) in ratios.items():
            output[name] = quotient(counts[numerator], counts[denominator])
        output["selected_context_recall"] = quotient(counts["selected_context_recall"], counts["answerable"])
        return [output[column] for column in SELECTION_COLUMNS]


def group_names(question):
    return ("all", question.language, f"category:{question.category}", f"{question.language}:{question.category}")


def dimensions(corpus, search, questions):
    if len(questions) != len(search):
        raise ValueError("Each question needs a candidate ranking, which may be empty")
    visibility = {entry.id: entry.visibility for entry in corpus.entries}
    summaries = defaultdict(Accumulator)
    for question, ranking in zip(questions, search):
        for group in group_names(question):
            summaries[group].add(question, ranking, visibility)
    return {group: stats.compact() for group, stats in sorted(summaries.items())}


def selection_dimensions(corpus, search, selected, questions):
    if not len(questions) == len(search) == len(selected):
        raise ValueError("Each question needs both candidates and selected context")
    visibility = {entry.id: entry.visibility for entry in corpus.entries}
    summaries = defaultdict(SelectionAccumulator)
    for question, candidates, context in zip(questions, search, selected):
        for group in group_names(question):
            summaries[group].add(question, candidates, context, visibility)
    return {group: stats.compact() for group, stats in sorted(summaries.items())}
