"""Generate a blinded review and a separate revealing key from completed validation runs.

Usage: python3 -B Tests/Intelligence/blind.py review.md key.json ibm:O2 e4:O2
Include additional model:mode pairs as needed. This command never runs inference.
"""
import argparse
import hashlib
import html
import json
from pathlib import Path
import random
import re
import sys

from score import apply_reading, output_shape, valid_quote


HERE = Path(__file__).resolve().parent
VALIDATION = HERE / 'Corpus/validation.json'
PREDICTIONS = HERE.parents[1] / '.local/intelligence/results/validate'
CELL_SPECS = ('Reading', 'Tasks and reminders', 'Moodlets', 'Completed actions', 'Progress')


def label_list(items):
    return '\n'.join(items) if items else 'None'


def evidence(quote, source):
    warning = '' if valid_quote(quote, source) else ' [Evidence is not an exact source fragment]'
    return f'“{quote}”{warning}'


def due_and_alert(due, notify):
    return f'{due or "no date"}, {"alert requested" if notify else "no alert"}'


def annotation_cells(entry):
    return [
        entry['text'],
        label_list([f'{item["contains"]} ({due_and_alert(item["due"], item["notify"])})'
                    for item in entry['tasks']]),
        label_list(entry['moods']),
        label_list(entry['completed']),
        label_list(entry['progress']),
    ]


def prediction_cells(entry, row):
    output = row.get('output')
    if row.get('ok') is not True or not output_shape(output):
        return ['Unavailable (failed run or invalid structured output)'] * len(CELL_SPECS)
    source = entry['text']
    reading = apply_reading(output['reading'], source)
    if reading is None:
        reading = 'Unusable sparse edits (ambiguous, missing or overlapping source spans). Proposed edits:\n' + json.dumps(output['reading'], ensure_ascii=False)
    tasks = [f'{title} ({due_and_alert(due, notify)})\n{evidence(quote, source)}'
             for quote, title, due, notify in output['tasks']]
    moods = [f'{label}\n{evidence(quote, source)}' for quote, label in output['moods']]
    return [reading, label_list(tasks), label_list(moods),
            label_list([evidence(quote, source) for quote in output['done']]),
            label_list([evidence(quote, source) for quote in output['progress']])]


def cell(value):
    # Protect the Markdown table and preserve visible punctuation and paragraph breaks.
    markdown_special = {ord(character): f'&#{ord(character)};' for character in '|`*_[]~\\'}
    escaped = html.escape(value, quote=False).translate(markdown_special)
    return escaped.replace('\r\n', '\n').replace('\r', '\n').replace('\n', '<br>')


def table_row(values):
    return '| ' + ' | '.join(cell(value) for value in values) + ' |'


REVIEW_INTRO = '''# Hushmind Lab — Blinded journal review

These 24 fictional validation examples include written entries and transcripts in English and Romanized Hinglish. Each table starts with the original journal and the reference interpretation. The remaining columns contain the outputs of different analysis configurations, including the native baseline. Their anonymous labels are independently shuffled for each example. The revealing key is separate.

Please assess the readings and observations independently using these criteria.

- Meaning and personal voice, including names, quantities, uncertainty, negation, slang, code-switching and emphasis.
- Natural paragraphing, readability and respect for already clean writing.
- Useful personal tasks and dates, with particular attention to incorrect or unsupported timed reminders.
- Correct mood attribution, completions and partial progress. Consider whether the evidence actually supports the observation.

The reference annotations are narrow expected observations, and alternate good readings or phrasings may be acceptable. An exact source quote alone cannot establish interpretation. Failed outputs and unusable sparse edits are explicitly identified. No human ratings have been assigned.

For each example, record the preferred reading, any factual or voice changes, missed or unsupported observations, and any incorrect reminder candidates. Note disagreements with the supplied interpretation as well.
'''


def build_review(entries, native_rows, candidate_rows, seed, corpus_sha=None):
    rng = random.Random(seed)
    review = [REVIEW_INTRO]
    key = {'schema_version': 1, 'seed': seed, 'validation_sha256': corpus_sha,
           'configurations': ['native', *candidate_rows], 'examples': []}
    for index, entry in enumerate(entries, 1):
        identifier = entry['id']
        choices = [('native', native_rows[identifier])]
        choices.extend((name, rows[identifier]) for name, rows in candidate_rows.items())
        rng.shuffle(choices)
        labels = [chr(ord('A') + position) for position in range(len(choices))]
        review.extend([
            f'## Example {index:02d}',
            '',
            table_row(['Item', 'Original / expected observations', *labels]),
            table_row(['---'] * (len(labels) + 2)),
        ])
        columns = [annotation_cells(entry)] + [prediction_cells(entry, row) for _, row in choices]
        for item, values in zip(CELL_SPECS, zip(*columns)):
            review.append(table_row([item, *values]))
        review.extend(['', '**Review notes**', '', ''])
        key['examples'].append({'example': index, 'fixture_id': identifier,
                                'columns': {label: name for label, (name, _) in zip(labels, choices)}})
    return '\n'.join(review), key


def load_inputs(configurations):
    if len(set(configurations)) != len(configurations) or len(configurations) > 25:
        raise ValueError('duplicate or too many configurations')
    corpus_bytes = VALIDATION.read_bytes()
    entries = json.loads(corpus_bytes)
    identifiers = {entry['id'] for entry in entries}
    if len(entries) != 24 or len(identifiers) != len(entries):
        raise ValueError('expected all 24 unique validation cases')
    native_list = json.loads((PREDICTIONS / 'native.json').read_text())
    native_rows = {row['id']: row for row in native_list}
    if len(native_list) != len(native_rows) or set(native_rows) != identifiers:
        raise ValueError('native validation predictions incomplete or duplicated')
    candidate_rows = {}
    for configuration in configurations:
        parsed = re.fullmatch(r'([A-Za-z0-9_-]+):(O[123]x?)', configuration)
        if not parsed:
            raise ValueError('invalid model:mode configuration')
        model, mode = parsed.groups()
        rows = {}
        for identifier in identifiers:
            row = json.loads((PREDICTIONS / model / f'{identifier}-{mode}.json').read_text())
            if row['id'] != identifier or row.get('mode', mode) != mode:
                raise ValueError('candidate validation result metadata mismatch')
            rows[identifier] = row
        candidate_rows[configuration] = rows
    return entries, native_rows, candidate_rows, hashlib.sha256(corpus_bytes).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('review', type=Path)
    parser.add_argument('key', type=Path)
    parser.add_argument('configurations', nargs='+', metavar='model:mode')
    parser.add_argument('--seed', type=int, default=3202)
    args = parser.parse_args()
    try:
        if args.review.resolve() == args.key.resolve():
            raise ValueError('review and key must have different paths')
        entries, native_rows, candidate_rows, corpus_sha = load_inputs(args.configurations)
        review, key = build_review(entries, native_rows, candidate_rows, args.seed, corpus_sha)
        args.review.write_text(review.rstrip() + '\n', encoding='utf-8')
        args.key.write_text(json.dumps(key, indent=2, ensure_ascii=True) + '\n', encoding='utf-8')
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        print('Could not generate review. Verify output paths, configurations, and the complete validation prediction files.', file=sys.stderr)
        return 1
    print(f'Generated {len(entries)} blinded examples and separate key.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
