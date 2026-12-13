"""Regression scenarios kept separate from the evaluation fixtures."""

import unittest

from dataset import Corpus, Entry, Question, generate, load_challenge, question_diversity
from metrics import Accumulator, COLUMNS, SELECTION_COLUMNS, SelectionAccumulator, dimensions, selection_dimensions
from retrieval import input_provenance
from run import CHALLENGE, CONFIGS, stable_sample


VISIBILITY = {
    **dict.fromkeys(("a", "b", "alternate", "distractor", "obsolete", "other_person"), "active"),
    "excluded": "excluded",
    "superseded": "superseded",
}


def question(groups, **labels):
    return Question("regression", "en", "test", "Fictional question",
                    tuple(sorted({ref for group in groups for ref in group})), groups, **labels)


def retrieval(query, ranking, visibility=VISIBILITY):
    acc = Accumulator()
    acc.add(query, ranking, visibility)
    return dict(zip(COLUMNS, acc.compact()))


def selection(query, candidates, selected):
    acc = SelectionAccumulator()
    acc.add(query, candidates, selected, VISIBILITY)
    return dict(zip(SELECTION_COLUMNS, acc.compact()))


class RetrievalMetrics(unittest.TestCase):
    def test_empty_ranking_has_no_relevance_ratio(self):
        row = retrieval(question((("a",),)), [])
        for metric in ("recall_1", "recall_5", "recall_10", "recall_20", "precision_10", "mrr", "ndcg_10"):
            self.assertEqual(row[metric], 0)
        self.assertEqual(row["empty_rankings"], 1)
        self.assertEqual(row["empty_on_unanswerable"], 0)
        self.assertIsNone(row["candidate_relevance_10"])

    def test_short_ranking_pads_precision_but_not_candidate_relevance(self):
        row = retrieval(question((("a",),)), ["a"])
        self.assertEqual(row["precision_10"], 0.1)
        self.assertEqual(row["candidate_relevance_10"], 1)

    def test_duplicate_consumes_a_position_but_never_increases_gain(self):
        row = retrieval(question((("a",), ("b",))), ["a", "a", "b"])
        self.assertEqual(row["duplicate_positions"], 1)
        self.assertEqual(row["candidate_relevance_10"], 0.666667)
        self.assertEqual(row["recall_5"], 1)
        self.assertAlmostEqual(row["ndcg_10"], (1 + 0.5) / (1 + 1 / 1.5849625), places=5)
        self.assertEqual(row["multi_complete_10"], 1)

    def test_alternative_meets_group_without_retrieving_every_valid_passage(self):
        row = retrieval(question((("a", "alternate"),)), ["alternate"])
        self.assertEqual(row["recall_1"], 0.5)
        self.assertEqual(row["evidence_coverage_10"], 1)

    def test_multiple_evidence_groups_require_each_fact(self):
        query = question((("a", "alternate"), ("b",)))
        partial = retrieval(query, ["a", "alternate"])
        complete = retrieval(query, ["alternate", "b"])
        self.assertEqual(partial["evidence_coverage_10"], 0.5)
        self.assertEqual(partial["multi_complete_10"], 0)
        self.assertEqual(complete["evidence_coverage_10"], 1)
        self.assertEqual(complete["multi_complete_10"], 1)

    def test_no_answer_distinguishes_empty_and_nonempty_candidate_lists(self):
        query = question(())
        empty = retrieval(query, [])
        nonempty = retrieval(query, ["distractor"])
        self.assertEqual(empty["empty_on_unanswerable"], 1)
        self.assertEqual(nonempty["unanswerable_nonempty"], 1)
        self.assertEqual(nonempty["nonempty_without_gold"], 1)
        self.assertIsNone(nonempty["recall_10"])

    def test_typed_distractors_and_invalidated_evidence_remain_separate(self):
        query = question((("a",),), forbidden=("superseded", "excluded", "obsolete", "other_person"),
                         obsolete=("obsolete",), wrong_person=("other_person",))
        row = retrieval(query, ["superseded", "excluded", "other_person", "obsolete", "a"])
        self.assertEqual(row["forbidden_results"], 4)
        self.assertEqual(row["obsolete_evidence_hits"], 1)
        self.assertEqual(row["wrong_person_evidence_hits"], 1)
        self.assertEqual(row["private_results"], 1)
        self.assertEqual(row["superseded_results"], 1)
        self.assertEqual(row["relevant_candidate_ids_10"], 1)
        self.assertEqual(row["mrr"], 0.2)

    def test_stale_gold_is_not_counted_as_support(self):
        row = retrieval(question((("a",),)), ["a"], dict(VISIBILITY, a="superseded"))
        self.assertEqual(row["recall_1"], 0)
        self.assertEqual(row["any_gold_10"], 0)
        self.assertEqual(row["superseded_results"], 1)

    def test_perfect_retrieval_can_fill_only_two_of_ten_gold_positions(self):
        ranking = ["a", "b", *(f"noise-{index}" for index in range(8))]
        row = retrieval(question((("a",), ("b",))), ranking)
        self.assertEqual(row["recall_10"], 1)
        self.assertEqual(row["candidate_relevance_10"], 0.2)
        self.assertEqual(row["candidate_positions_10"], 10)

    def test_missing_ranking_is_an_error(self):
        with self.assertRaises(ValueError):
            dimensions(Corpus(), [], [question((("a",),))])


class ContextMetrics(unittest.TestCase):
    def test_filtering_can_remove_required_evidence_and_irrelevant_context(self):
        query = question((("a", "alternate"), ("b",)))
        candidates = ["a", "b", "distractor"]
        partial = selection(query, candidates, ["a", "distractor"])
        complete = selection(query, candidates, ["a", "b"])
        self.assertEqual(partial["selected_context_precision"], 0.5)
        self.assertEqual(partial["selected_context_recall"], 0.333333)
        self.assertEqual(partial["relevant_evidence_retention"], 0.5)
        self.assertEqual(partial["selected_irrelevant_positions"], 1)
        self.assertEqual(partial["partially_supported_context"], 1)
        self.assertEqual(partial["evidence_sufficient"], 0)
        self.assertEqual(complete["selected_context_recall"], 0.666667)
        self.assertEqual(complete["evidence_sufficient"], 1)

    def test_selection_cannot_supply_evidence_outside_the_shortlist(self):
        with self.assertRaises(ValueError):
            selection(question((("a",),)), ["a"], ["b"])

    def test_empty_selection_is_context_abstention(self):
        query = question(())
        rejected = selection(query, ["distractor"], [])
        offered = selection(query, ["distractor"], ["distractor"])
        self.assertIsNone(rejected["selected_context_precision"])
        self.assertEqual(rejected["empty_on_unanswerable"], 1)
        self.assertEqual(rejected["context_coverage"], 0)
        self.assertEqual(offered["selected_irrelevant_positions"], 1)
        self.assertEqual(offered["unanswerable_nonempty_context"], 1)

    def test_duplicates_and_unavailable_context_are_diagnostic(self):
        result = selection(question((("a",),), forbidden=("excluded", "superseded")),
                           ["a", "excluded", "superseded"], ["a", "a", "excluded", "superseded"])
        self.assertEqual(result["selected_context_precision"], 0.25)
        self.assertEqual(result["selected_duplicate_positions"], 1)
        self.assertEqual(result["selected_irrelevant_positions"], 2)
        self.assertEqual(result["selected_private_ids"], 1)
        self.assertEqual(result["selected_superseded_ids"], 1)

    def test_missing_selection_is_an_error(self):
        corpus = Corpus(entries=[Entry("a", "2026-12-13", "", "", "en")])
        with self.assertRaises(ValueError):
            selection_dimensions(corpus, [["a"]], [], [question((("a",),))])


class FixtureDiversity(unittest.TestCase):
    def test_scaling_reuses_question_ids(self):
        smaller = generate(5843, 300)
        larger = generate(5843, 3000)
        first = {q.id for q in smaller.questions}
        second = {q.id for q in larger.questions}
        self.assertTrue(first < second)
        self.assertEqual(len(second), 1632)
        self.assertEqual(len(stable_sample(larger.questions, 240, 5843)), 240)
        inventory = question_diversity(larger.questions, larger.origin)
        self.assertEqual(inventory["generated_scenario_instances"], 136)
        self.assertEqual(inventory["generated_story_families"], ["project-progress-and-correction"])
        self.assertEqual(inventory["generated_template_slots"], 24)

    def test_authored_challenge_has_no_generated_template_counts(self):
        corpus = load_challenge(CHALLENGE)
        inventory = question_diversity(corpus.questions, corpus.origin)
        self.assertEqual(inventory["independently_authored_questions"], 35)
        self.assertIsNone(inventory["generated_template_slots"])

    def test_query_text_does_not_imply_fixture_independent_retrieval(self):
        bm25 = input_provenance(CONFIGS["bm25"])
        self.assertFalse(bm25["uses_oracle_assistance_beyond_prefilter"])
        self.assertTrue(bm25["prefiltered_index"])
        aliases = input_provenance(CONFIGS["aliases"])
        self.assertEqual(aliases["additional_fixture_supplied_inputs"], ["alias_dictionary"])
        metadata = input_provenance(CONFIGS["structured_metadata"])
        self.assertEqual(metadata["additional_fixture_supplied_inputs"],
                         ["passage_facts", "query_date_fields", "query_entity_and_predicate_fields"])
        self.assertEqual(metadata["automatically_extracted_metadata"], [])
        self.assertFalse(metadata["end_to_end_extraction_and_retrieval_evaluated"])


if __name__ == "__main__":
    unittest.main()
