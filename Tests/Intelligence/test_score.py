"""Small synthetic tests of aggregate scoring, independent of all fixture splits."""
import unittest

from score import apply_reading, contains, evaluate, match, rate


def sample(identifier='sample', language='en', kind='clean'):
    text = 'Call Jo at 8 AM. Already painted the frame. I am not happy.'
    return {
        'id': identifier, 'language': language, 'kind': kind, 'text': text,
        'readings': [text, 'Call Jo at 8 AM.\n\nAlready painted the frame. I am not happy.'],
        'tasks': [{'contains': 'call jo', 'due': '2026-12-08T08:00', 'notify': True}],
        'moods': [], 'completed': ['painted the frame'], 'progress': [],
    }


def prediction(identifier='sample', **overrides):
    output = {'tasks': [['Call Jo', 'Call Jo', '2026-12-08T08:00', True]],
              'moods': [], 'done': ['painted the frame'], 'progress': [], 'reading': []}
    output.update(overrides)
    return {'id': identifier, 'ok': True, 'output': output}


class ScoreTests(unittest.TestCase):
    def test_one_to_one_matching_and_exact_evidence(self):
        task = ['Call Jo', 'Call Jo', '2026-12-08T08:00', True]
        row = prediction(tasks=[task, task], done=['painted the frame', 'PAINTED THE FRAME'])
        report = evaluate([sample()], [row])['all']
        self.assertEqual(report['tasks']['matched'], 1)
        self.assertEqual(report['tasks']['false_positives'], 1)
        self.assertEqual(report['done']['false_positives'], 1)
        self.assertEqual(report['done']['exact_evidence']['numerator'], 1)
        self.assertEqual(report['notifications']['unsupported_or_incorrect'], 1)
        self.assertEqual(match(['a', 'b'], ['a', 'b'], lambda p, g: p == 'a' or p == g), {0: 0, 1: 1})
        self.assertFalse(contains('callback', 'call'))

    def test_unsupported_dates_and_unverified_titles(self):
        row = prediction(tasks=[['Call Jo', 'Drive home', '2026-12-08T08:00', True]])
        report = evaluate([sample()], [row])['all']
        self.assertEqual(report['tasks']['matched'], 1)
        self.assertEqual(report['tasks']['strict_title_anchor_match']['matched'], 0)
        self.assertEqual(report['notifications']['unsupported_or_title_anchor_unverified'], 1)
        report = evaluate([sample()], [prediction(tasks=[['Call Jo', 'Call Jo', '2026-12-08T25:00', True]])])['all']
        self.assertEqual(report['dates']['false_positives'], 1)
        self.assertEqual(report['dates']['false_negatives'], 1)
        self.assertEqual(report['dates']['valid_due_formats']['numerator'], 0)
        self.assertEqual(report['notifications']['unsupported_or_incorrect'], 1)

    def test_organization_risk_and_reference_matching(self):
        original = sample()
        report = evaluate([original], [prediction(reading=original['readings'][1])])['all']['organization']
        self.assertEqual(report['same_word_sequence']['numerator'], 1)
        self.assertEqual(report['exact_any_reference']['numerator'], 1)
        self.assertEqual(report['critical_lexical_change_risk']['numerator'], 0)
        report = evaluate([original], [prediction(reading=[['not happy', 'happy']])])['all']['organization']
        self.assertEqual(report['negation_uncertainty_change_risk']['numerator'], 1)
        self.assertEqual(report['critical_lexical_change_risk']['numerator'], 1)
        self.assertEqual(report['same_word_sequence']['numerator'], 0)

    def test_sparse_edits_apply_to_original_spans(self):
        self.assertIsNone(apply_reading([['ab', 'X'], ['bc', 'Y']], 'abcdef'))
        self.assertIsNone(apply_reading([['a', 'X']], 'abcabc'))
        self.assertIsNone(apply_reading([['', 'X']], 'abcdef'))
        self.assertIsNone(apply_reading([['a', 'X'], ['X', 'Y']], 'abcdef'))
        self.assertEqual(apply_reading([['cd', 'Y'], ['ab', 'X']], 'abcdef'), 'XYef')
        report = evaluate([sample()], [prediction(reading=[['nonexistent quote', 'new']])])['all']['organization']
        self.assertEqual(report['yield']['numerator'], 0)
        self.assertEqual(report['unsafe_or_ambiguous_sparse_edits'], 1)

    def test_subset_failure_counts_and_language_groups(self):
        corpus = [sample(), sample('other', 'hi-Latn', 'longVoice')]
        report = evaluate(corpus, [{'id': 'sample', 'ok': False, 'output': None}])
        self.assertEqual(report['all']['selection_coverage']['denominator'], 2)
        self.assertEqual(report['all']['selection_coverage']['numerator'], 1)
        self.assertEqual(report['en']['structured_output_valid']['numerator'], 0)
        self.assertEqual(report['all']['tasks']['false_negatives'], 1)
        self.assertEqual(report['hi-Latn']['tasks']['expected'], 0)
        self.assertIsNone(report['hi-Latn']['tasks']['precision']['rate'])
        self.assertEqual(report['all']['organization']['by_kind']['clean']['yield']['denominator'], 1)
        self.assertEqual(report['all']['organization']['yield']['numerator'], 0)
        self.assertIsNone(rate(0, 0)['wilson95'])
        self.assertEqual(rate(1, 1)['wilson95'][1], 1)

    def test_duplicate_unknown_or_malformed_input(self):
        with self.assertRaises(ValueError):
            evaluate([sample()], [prediction(), prediction()])
        with self.assertRaises(ValueError):
            evaluate([sample()], [prediction('other')])
        row = prediction(tasks=[['Call Jo', 'Call Jo', '', 'true']])
        report = evaluate([sample()], [row])['all']
        self.assertEqual(report['structured_output_valid']['numerator'], 0)
        self.assertEqual(report['tasks']['false_negatives'], 1)


if __name__ == '__main__':
    unittest.main()
