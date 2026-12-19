"""Aggregate fictional-fixture predictions without printing source text or individual answers.

Usage: python3 -B Tests/Intelligence/score.py CORPUS.json predictions.json
Each prediction supplies id, ok and output (tasks, moods, done, progress,
reading). Evaluate only predicted IDs, counting failed rows as missed gold.
The corpus's literal anchors are deliberately limited lexical proxies; reports
must be accompanied by independent review of interpretation and personal voice.
"""
import argparse
from collections import Counter
from datetime import datetime
from difflib import SequenceMatcher
import json
import math
from pathlib import Path
import re
import sys


LANGUAGES = ('en', 'hi-Latn')
KINDS = ('clean', 'messy', 'shortVoice', 'longVoice')
FIELDS = ('tasks', 'moods', 'done', 'progress', 'reading')
WORD = re.compile(r"[^\W_]+(?:['’][^\W_]+)*", re.UNICODE)
NUMBER = re.compile(r'\d+(?:[.,:/-]\d+)*')
DATE_FORMAT = re.compile(r'\d{4}-\d{2}-\d{2}(?:T\d{2}:\d{2})?')
FILLERS = set('uh um uhh umm erm hmm'.split())
# These closed lists deliberately flag possible risks, including false alarms.
PROTECTED = {
    'negation_uncertainty': set("no not never none nobody nothing neither nor cannot can't couldn't won't wouldn't shouldn't don't didn't doesn't isn't aren't wasn't weren't haven't hasn't hadn't maybe might could probably perhaps possibly unsure uncertain if unless nahi nahin nai mat shayad agar pata mumkin".split()),
    'time_quantity': set('today tomorrow yesterday monday tuesday wednesday thursday friday saturday sunday january february march april may june july august september october november december morning afternoon evening night am pm one two three four five six seven eight nine ten eleven twelve half twice dozen hundred thousand zero aaj kal parson subah shaam raat ek do teen char chaar paanch cheh saat aath nau dus aadha'.split()),
    'first_person': set("i me my mine myself we us our ours ourselves i'm i've i'll i'd main mai mein mujhe mera meri mere hum hume humne hamara apna apni".split()),
    'profanity': set('fuck fucking fucked shit bullshit damn bloody asshole bitch bc mc'.split()),
}


def words(value):
    return WORD.findall(value.casefold().replace('’', "'"))


def contains(value, anchor):
    haystack = ' '.join(words(value))
    needle = ' '.join(words(anchor))
    return bool(needle) and (' ' + needle + ' ') in (' ' + haystack + ' ')


def valid_quote(quote, source):
    return bool(quote.strip()) and quote in source


def check_pairs(value):
    return isinstance(value, list) and all(
        isinstance(pair, list) and len(pair) == 2 and all(isinstance(part, str) for part in pair)
        for pair in value
    )


def output_shape(output):
    if not isinstance(output, dict) or set(output) != set(FIELDS):
        return False
    tasks = output['tasks']
    return (
        isinstance(tasks, list)
        and all(isinstance(task, list) and len(task) == 4
                and all(isinstance(part, str) for part in task[:3]) and isinstance(task[3], bool)
                for task in tasks)
        and check_pairs(output['moods'])
        and all(isinstance(output[key], list) and all(isinstance(item, str) for item in output[key])
                for key in ('done', 'progress'))
        and (isinstance(output['reading'], str) or check_pairs(output['reading']))
    )


def apply_reading(reading, source):
    """Apply O2 spans against the original only; ambiguous or intersecting edits fail."""
    if isinstance(reading, str):
        return reading
    spans = []
    for old, new in reading:
        start = source.find(old)
        if not old or start < 0 or source.find(old, start + 1) >= 0:
            return None
        spans.append((start, start + len(old), new))
    spans.sort()
    previous_end = 0
    for start, end, _ in spans:
        if start < previous_end:
            return None
        previous_end = end
    organized = source
    for start, end, new in reversed(spans):
        organized = organized[:start] + new + organized[end:]
    return organized


def match(predictions, gold, matches):
    """Maximum-cardinality one-to-one matching; duplicate predictions count as extras."""
    assigned = {}

    def assign(predicted_index, tried):
        for gold_index, reference in enumerate(gold):
            if gold_index in tried or not matches(predictions[predicted_index], reference):
                continue
            tried.add(gold_index)
            if gold_index not in assigned or assign(assigned[gold_index], tried):
                assigned[gold_index] = predicted_index
                return True
        return False

    for index in range(len(predictions)):
        assign(index, set())
    return {predicted_index: gold_index for gold_index, predicted_index in assigned.items()}


def valid_due(value):
    if not DATE_FORMAT.fullmatch(value):
        return False
    try:
        datetime.fromisoformat(value)
    except ValueError:
        return False
    return True


def normalized_reading(value):
    # Keep punctuation, capitalization and paragraph breaks in the reference metric.
    return '\n'.join(re.sub(r'[^\S\n]+', ' ', line).strip() for line in value.strip().splitlines())


def subsequence(needle, haystack):
    remaining = iter(haystack)
    return all(any(candidate == item for candidate in remaining) for item in needle)


def reading_metrics(entry, reading, counts, totals):
    counts['reading_attempts'] += 1
    source = entry['text']
    output = apply_reading(reading, source)
    if output is None:
        counts['unsafe_or_ambiguous_sparse_edits'] += 1
        return

    counts['valid_readings'] += 1
    source_words = words(source)
    output_words = words(output)
    source_counts, output_counts = Counter(source_words), Counter(output_words)
    counts['exact_source_reading'] += output == source
    counts['same_word_sequence'] += output_words == source_words
    counts['output_words_in_source_order'] += subsequence(output_words, source_words)
    counts['all_source_words_in_output_order'] += subsequence(source_words, output_words)
    counts['only_punctuation_case_whitespace_or_filler_change'] += (
        [word for word in source_words if word not in FILLERS] == [word for word in output_words if word not in FILLERS]
        and subsequence(output_words, source_words)
    )
    counts['entries_with_added_words'] += bool(output_counts - source_counts)
    counts['entries_with_removed_words'] += bool(source_counts - output_counts)
    counts['added_word_occurrences'] += sum((output_counts - source_counts).values())
    counts['removed_word_occurrences'] += sum((source_counts - output_counts).values())
    counts['source_word_occurrences'] += len(source_words)
    counts['output_word_occurrences'] += len(output_words)
    sequence = SequenceMatcher(None, source_words, output_words, autojunk=False)
    totals['word_sequence_similarity'] += sequence.ratio()

    risk = NUMBER.findall(source) != NUMBER.findall(output)
    counts['digit_expression_change_risk'] += risk
    for name, markers in PROTECTED.items():
        changed = [word for word in source_words if word in markers] != [word for word in output_words if word in markers]
        counts[name + '_change_risk'] += changed
        risk |= changed
    # Capitalization is only a weak signal, especially for unpunctuated speech.
    # Flag disappearance of original capitalized words regardless of new casing.
    capitalized = Counter(word.casefold().replace('’', "'") for word in WORD.findall(source) if word[0].isupper())
    changed = bool(capitalized - output_counts)
    counts['capitalized_word_loss_risk'] += changed
    risk |= changed
    counts['critical_lexical_change_risk'] += risk

    references = [normalized_reading(reference) for reference in entry['readings']]
    comparison = normalized_reading(output)
    source_comparison = normalized_reading(source)
    score = max(SequenceMatcher(None, reference, comparison, autojunk=False).ratio() for reference in references)
    original_score = max(SequenceMatcher(None, reference, source_comparison, autojunk=False).ratio() for reference in references)
    totals['best_reference_character_similarity'] += score
    totals['original_reference_character_similarity'] += original_score
    totals['reference_similarity_delta'] += score - original_score
    counts['exact_any_reference'] += comparison in references
    counts['closer_to_reference_than_source'] += score > original_score
    counts['equal_or_closer_to_reference_than_source'] += score >= original_score
    counts['farther_from_reference_than_source'] += score < original_score


def extraction(entry, output, counts):
    source = entry['text']
    fields = {'tasks': entry['tasks'], 'moods': entry['moods'],
              'done': entry['completed'], 'progress': entry['progress']}
    matches = {}
    for field, gold in fields.items():
        predicted = output[field]
        counts[field + '_expected'] += len(gold)
        counts[field + '_predicted'] += len(predicted)
        counts[field + '_entries_with_gold'] += bool(gold)
        counts[field + '_entries_with_predictions'] += bool(predicted)
        quote = (lambda item: item[0]) if field in ('tasks', 'moods') else (lambda item: item)
        quote_valid = sum(valid_quote(quote(item), source) for item in predicted)
        counts[field + '_valid_evidence'] += quote_valid
        counts['references_expected'] += len(predicted)
        counts['references_valid'] += quote_valid
        if field == 'tasks':
            anchored = lambda item, ref: valid_quote(item[0], source) and contains(item[0], ref['contains']) and bool(item[1].strip())
            strict = lambda item, ref: anchored(item, ref) and contains(item[1], ref['contains'])
            counts['tasks_with_title_anchor_matched'] += len(match(predicted, gold, strict))
        elif field == 'moods':
            anchored = lambda item, ref: valid_quote(item[0], source) and item[1].strip().casefold() == ref.strip().casefold()
        else:
            anchored = lambda item, ref: valid_quote(item, source) and contains(item, ref)
        matched = match(predicted, gold, anchored)
        matches[field] = matched
        counts[field + '_matched'] += len(matched)
        counts[field + '_entries_with_matches'] += bool(matched)
        counts[field + '_entries_all_gold_matched'] += bool(gold) and len(matched) == len(gold)

    expected = entry['tasks']
    counts['dated_tasks_expected'] += sum(ref['due'] is not None for ref in expected)
    counts['notifications_expected'] += sum(ref['notify'] for ref in expected)
    for index, (_, _, due, notify) in enumerate(output['tasks']):
        gold_index = matches['tasks'].get(index)
        reference = expected[gold_index] if gold_index is not None else None
        correct_due = reference is not None and due == (reference['due'] or '')
        counts['matched_tasks_exact_due'] += correct_due
        if due:
            counts['dated_tasks_predicted'] += 1
            counts['valid_due_formats'] += valid_due(due)
            counts['dated_tasks_correct'] += correct_due
        if notify:
            counts['notifications_predicted'] += 1
            counts['notifications_correct'] += bool(correct_due and reference['notify'] and valid_due(due) and 'T' in due)
            if correct_due and reference['notify'] and valid_due(due) and 'T' in due:
                counts['notifications_with_title_anchor'] += contains(output['tasks'][index][1], reference['contains'])


READING_COUNTS = (
    'exact_source_reading', 'same_word_sequence', 'output_words_in_source_order',
    'all_source_words_in_output_order', 'only_punctuation_case_whitespace_or_filler_change',
    'entries_with_added_words', 'entries_with_removed_words', 'digit_expression_change_risk',
    *(name + '_change_risk' for name in PROTECTED), 'capitalized_word_loss_risk',
    'critical_lexical_change_risk', 'exact_any_reference', 'closer_to_reference_than_source',
    'equal_or_closer_to_reference_than_source', 'farther_from_reference_than_source',
)
READING_TOTALS = ('word_sequence_similarity', 'best_reference_character_similarity',
                  'original_reference_character_similarity', 'reference_similarity_delta')


def rate(numerator, denominator):
    result = {'numerator': numerator, 'denominator': denominator, 'rate': None, 'wilson95': None}
    if denominator:
        p = numerator / denominator
        z = 1.959963984540054
        adjustment = 1 + z*z / denominator
        center = (p + z*z / (2 * denominator)) / adjustment
        radius = z * math.sqrt((p * (1 - p) + z*z / (4 * denominator)) / denominator) / adjustment
        result.update(rate=p, wilson95=[max(0.0, center - radius), min(1.0, center + radius)])
    return result


def precision_recall(matched, predicted, expected):
    return {'matched': matched, 'predicted': predicted, 'expected': expected,
            'false_positives': predicted - matched, 'false_negatives': expected - matched,
            'precision': rate(matched, predicted), 'recall': rate(matched, expected)}


def summarize_readings(counts, totals, selected):
    valid = counts['valid_readings']
    return {
        'yield': rate(valid, selected),
        'attempts': counts['reading_attempts'],
        'unsafe_or_ambiguous_sparse_edits': counts['unsafe_or_ambiguous_sparse_edits'],
        **{name: rate(counts[name], valid) for name in READING_COUNTS},
        **{name: counts[name] for name in ('added_word_occurrences', 'removed_word_occurrences',
                                           'source_word_occurrences', 'output_word_occurrences')},
        **{name: {'n': valid, 'mean': totals[name] / valid if valid else None} for name in READING_TOTALS},
    }


def summarize(entries, predictions):
    counts, totals = Counter(), Counter()
    kind_counts = {kind: Counter() for kind in KINDS}
    kind_totals = {kind: Counter() for kind in KINDS}
    empty = {'tasks': [], 'moods': [], 'done': [], 'progress': []}
    for entry in entries:
        if entry['id'] not in predictions:
            continue
        prediction = predictions[entry['id']]
        counts['selected'] += 1
        kind = entry['kind']
        kind_counts[kind]['selected'] += 1
        ok = prediction.get('ok') is True
        counts['worker_ok'] += ok
        output = prediction.get('output')
        usable = ok and output_shape(output)
        counts['usable'] += usable
        extraction(entry, output if usable else empty, counts)
        if usable:
            reading_counts, reading_totals = Counter(), Counter()
            reading_metrics(entry, output['reading'], reading_counts, reading_totals)
            counts.update(reading_counts)
            totals.update(reading_totals)
            kind_counts[kind].update(reading_counts)
            kind_totals[kind].update(reading_totals)

    selected = counts['selected']
    result = {
        'selection_coverage': rate(selected, len(entries)),
        'worker_ok': rate(counts['worker_ok'], selected),
        'structured_output_valid': rate(counts['usable'], selected),
        'exact_evidence': rate(counts['references_valid'], counts['references_expected']),
    }
    for field in ('tasks', 'moods', 'done', 'progress'):
        result[field] = precision_recall(counts[field + '_matched'], counts[field + '_predicted'], counts[field + '_expected'])
        result[field].update(
            exact_evidence=rate(counts[field + '_valid_evidence'], counts[field + '_predicted']),
            entry_prediction_coverage=rate(counts[field + '_entries_with_predictions'], selected),
            entry_with_any_gold_matched=rate(counts[field + '_entries_with_matches'], counts[field + '_entries_with_gold']),
            entry_with_all_gold_matched=rate(counts[field + '_entries_all_gold_matched'], counts[field + '_entries_with_gold']),
        )
    result['tasks']['strict_title_anchor_match'] = precision_recall(counts['tasks_with_title_anchor_matched'], counts['tasks_predicted'], counts['tasks_expected'])
    result['dates'] = precision_recall(counts['dated_tasks_correct'], counts['dated_tasks_predicted'], counts['dated_tasks_expected'])
    result['dates']['matched_tasks_exact_due_including_no_due'] = rate(counts['matched_tasks_exact_due'], counts['tasks_matched'])
    result['dates']['valid_due_formats'] = rate(counts['valid_due_formats'], counts['dated_tasks_predicted'])
    result['notifications'] = precision_recall(counts['notifications_correct'], counts['notifications_predicted'], counts['notifications_expected'])
    result['notifications']['unsupported_or_incorrect'] = counts['notifications_predicted'] - counts['notifications_correct']
    result['notifications']['title_anchor_not_verified'] = counts['notifications_correct'] - counts['notifications_with_title_anchor']
    result['notifications']['unsupported_or_title_anchor_unverified'] = counts['notifications_predicted'] - counts['notifications_with_title_anchor']
    result['organization'] = summarize_readings(counts, totals, selected)
    result['organization']['by_kind'] = {
        kind: summarize_readings(kind_counts[kind], kind_totals[kind], kind_counts[kind]['selected'])
        for kind in KINDS
    }
    return result


LIMITATIONS = [
    'Selected prediction IDs define the scoring subset. Failed or malformed outputs count as missing all gold observations and unusable readings. Unselected entries are disclosed by selection coverage and excluded from quality denominators.',
    'Confidence intervals are descriptive Wilson 95% binomial intervals. Entries and observations are not independent random population samples; pilot selection and related cases limit inference. Empty denominators produce null estimates.',
    'Task, completion and progress matches require exact contiguous source quotes and whole-word annotated anchors after case and punctuation normalization, with one-to-one matching. Task titles are required but primary extraction matches use evidence anchors. A separate strict title-anchor metric detects possible title mismatches and also penalizes legitimate paraphrases.',
    'Mood gold contains labels rather than annotated evidence spans. Matching the label plus an exact source fragment cannot establish emotional attribution or validate semantic correctness of the fragment.',
    'Dates and notifications are correct only for one-to-one matched tasks with the exact expected local date/time and, for notifications, an explicit annotated timed request. These are proposed notification candidates; the scorer cannot verify actual notification behavior or judge title paraphrases. The combined unsupported-or-title-anchor-unverified count is the more conservative risk proxy.',
    'Structured validity checks worker success and the expected JSON field shape. Exact evidence checks only extraction quotes from usable output. Ambiguous or overlapping sparse edits are rejected against the original; evidence span and semantic validation in the app are separate checks.',
    'Organization metrics use lexical order, marker changes, additions/removals, source equality and nearest-reference character similarity as transparent proxies. Protected-marker lists are incomplete; capitalization is unreliable for names, and token equivalence cannot establish factual or personal voice preservation. Sparse editing may omit meaningful interjections.',
    'Reference similarity and changes from source are readability proxies that can reward superficial matching. They do not substitute for blinded human review, meaning-preservation judgments or multiple genuinely acceptable references.',
    'Original source storage, privacy, manual corrections, native notification permissions and scheduling, resource usage and actual Whisper transcript errors require independent tests; these are outside this aggregate scorer.',
]


def evaluate(corpus, rows):
    if not isinstance(corpus, list) or not isinstance(rows, list):
        raise ValueError('expected JSON arrays')
    known = set()
    for entry in corpus:
        identifier = entry['id']
        if not isinstance(identifier, str) or identifier in known or entry['language'] not in LANGUAGES or entry['kind'] not in KINDS:
            raise ValueError('invalid corpus metadata')
        if not isinstance(entry['readings'], list) or not entry['readings'] or not all(isinstance(reference, str) for reference in entry['readings']):
            raise ValueError('missing reading references')
        known.add(identifier)
    predictions = {}
    for row in rows:
        identifier = row['id']
        if not isinstance(identifier, str) or identifier not in known or identifier in predictions:
            raise ValueError('duplicate or unknown prediction ID')
        predictions[identifier] = row
    return {'schema_version': 1, 'limitations': LIMITATIONS,
            'all': summarize(corpus, predictions),
            **{language: summarize([entry for entry in corpus if entry['language'] == language], predictions)
               for language in LANGUAGES}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('corpus', type=Path)
    parser.add_argument('predictions', type=Path)
    args = parser.parse_args()
    try:
        report = evaluate(json.loads(args.corpus.read_text()), json.loads(args.predictions.read_text()))
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        # Never print source text, individual answers, IDs or local paths on error.
        print('Scoring failed: invalid corpus or predictions input.', file=sys.stderr)
        return 1
    print(json.dumps(report, indent=2, ensure_ascii=True, allow_nan=False))
    return 0


if __name__ == '__main__':
    sys.exit(main())
