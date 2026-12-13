"""SQLite retrieval variants. All candidates originate in the permitted index."""

from collections import defaultdict
from dataclasses import dataclass, replace
from datetime import date, timedelta
import re
import sqlite3
import time
import unicodedata


TOKEN = re.compile(r"[^\W_]+", re.UNICODE)
STOP = frozenset("""
a about actually after again all alawa an and are as at baad be been before boi but by can did do does
doing during ek end few find fir for from geyi gaya had hai has have he how hua if in into is it its
ka kab kahan kaise kar ke ki kis kisi ko koi kya laao liye me mein mera more my na ne next of
on one or other our out over pe pehle rahe record s settled se she should show so some take than that
the their them then there these they thi this those through to too us wala was we what when where
whether which who will with wo would yeh you your
""".split())
SPELLINGS = {
    "asignment": "assignment", "assignmnt": "assignment", "applikaishan": "application",
    "applicashun": "application", "draaft": "draft", "programme": "program", "prograam": "program",
    "pichhle": "pichle", "nahin": "nahi", "nai": "nahi", "chhoda": "chhoda", "chor": "chhod",
    "khatm": "khatam", "mukkamal": "mukammal", "kaam-kaar": "kaam",
}


def words(text):
    return TOKEN.findall(text.casefold())


def normalize(text):
    text = unicodedata.normalize("NFKD", text.casefold())
    text = "".join(character for character in text if not unicodedata.combining(character))
    return " ".join(SPELLINGS.get(word, word) for word in words(text))


def quote(tokens):
    return '"' + " ".join(tokens) + '"'


@dataclass(frozen=True)
class Configuration:
    name: str
    method: str = "bm25"
    normalized: bool = False
    alias: bool = False
    weight: float = 1.0
    phrase: bool = False
    prefix: bool = False
    window: bool = False
    metadata: bool = False
    structured: str = ""
    diversity: float = 0.0
    graph: bool = False
    recency: float = 0.0
    abstain: float = 0.0
    pool: int = 25
    limit: int = 20


def variants():
    base = Configuration("bm25")
    fusion = replace(base, name="fusion", normalized=True, alias=True, structured="rrf")
    mixed = replace(fusion, name="combined", window=True, diversity=0.28, abstain=0.44)
    return (
        replace(base, name="journal_reference", method="journal"),
        replace(base, name="exact", method="exact"),
        replace(base, name="fts_recency", method="fts"),
        base,
        replace(base, name="field_bm25", weight=2.4),
        replace(base, name="normalization", normalized=True),
        replace(base, name="phrase", phrase=True),
        replace(base, name="prefix", prefix=True),
        replace(base, name="temporal", window=True),
        replace(base, name="recency", recency=0.30),
        replace(base, name="aliases", alias=True),
        replace(base, name="structured", structured="only"),
        replace(base, name="structured_metadata", structured="only", metadata=True, window=True),
        replace(base, name="structured_boost", structured="boost"),
        replace(base, name="fusion_raw", structured="rrf"),
        fusion,
        replace(fusion, name="fusion_diversity", diversity=0.28),
        replace(fusion, name="fusion_graph", graph=True),
        replace(fusion, name="fusion_metadata", metadata=True, window=True),
        replace(base, name="lightweight", normalized=True, alias=True, abstain=0.44),
        replace(mixed, name="combined_text", window=False),
        mixed,
        replace(mixed, name="combined_graph", graph=True),
        replace(mixed, name="ablate_normalization", normalized=False),
        replace(mixed, name="ablate_aliases", alias=False),
        replace(mixed, name="ablate_fusion", structured=""),
        replace(mixed, name="ablate_diversity", diversity=0.0),
        replace(mixed, name="ablate_abstention", abstain=0.0),
        replace(mixed, name="sweep_title_weight_low", weight=1.6),
        replace(mixed, name="sweep_title_weight_high", weight=4.0),
        replace(mixed, name="sweep_pool_20", pool=20),
        replace(mixed, name="sweep_pool_40", pool=40),
        replace(mixed, name="sweep_limit_5", limit=5),
        replace(mixed, name="sweep_limit_10", limit=10),
        replace(mixed, name="sweep_recency_10", recency=0.10),
        replace(mixed, name="sweep_recency_25", recency=0.25),
    )


def input_provenance(config):
    supplied = []
    if config.alias:
        supplied.append("alias_dictionary")
    if config.structured:
        supplied.append("passage_facts")
    if config.graph:
        supplied.append("passage_links")
    if config.window:
        supplied.append("query_date_fields")
    if config.metadata:
        supplied.append("query_entity_and_predicate_fields")
    return {
        "query_text": True,
        "prefiltered_index": True,
        "fixture_supplied_prefilter_labels": ["privacy_state", "supersession_state"],
        "additional_fixture_supplied_inputs": supplied,
        "automatically_extracted_metadata": [],
        "uses_oracle_assistance_beyond_prefilter": bool(supplied),
        "end_to_end_extraction_and_retrieval_evaluated": False,
    }


class Aliases:
    def __init__(self, definitions):
        variants_by_first_word = defaultdict(list)
        for key, alternatives in sorted(definitions.items()):
            forms = tuple(dict.fromkeys((key, *alternatives)))
            for form in forms:
                tokens = tuple(words(form))
                if tokens:
                    variants_by_first_word[tokens[0]].append((tokens, forms))
        self.by_first = variants_by_first_word

    def lookup(self, tokens, normalized):
        output = set()
        for index, word in enumerate(tokens):
            for key, forms in self.by_first.get(word, ()):
                if tuple(tokens[index:index + len(key)]) == key:
                    output.update(
                        quote(words(normalize(form) if normalized else form)) for form in forms[:5]
                    )
                    if len(output) >= 10:
                        return tuple(sorted(output))[:10]
        return tuple(sorted(output))


SCHEMA = """
PRAGMA journal_mode = WAL;
PRAGMA synchronous = FULL;
CREATE TABLE evidence (
    rowid INTEGER PRIMARY KEY, id TEXT UNIQUE, captured TEXT NOT NULL,
    title TEXT, body TEXT, fold_title TEXT, fold_body TEXT
);
CREATE INDEX dates ON evidence(captured, rowid);
CREATE VIRTUAL TABLE raw USING fts5(title, body, content='evidence', content_rowid='rowid',
    tokenize='unicode61 remove_diacritics 2', prefix='2 3');
CREATE VIRTUAL TABLE folded USING fts5(fold_title, fold_body, content='evidence', content_rowid='rowid',
    tokenize='unicode61 remove_diacritics 2', prefix='2 3');
CREATE TABLE facts (
    rowid INTEGER PRIMARY KEY, evidence INTEGER NOT NULL REFERENCES evidence(rowid),
    entity TEXT NOT NULL, predicate TEXT NOT NULL, value TEXT NOT NULL, state TEXT NOT NULL,
    starts TEXT NOT NULL, ends TEXT NOT NULL
);
CREATE INDEX fact_lookup ON facts(entity, predicate, starts, ends);
CREATE INDEX fact_evidence ON facts(evidence);
CREATE VIRTUAL TABLE labels USING fts5(entity, predicate, value, state,
    content='facts', content_rowid='rowid', tokenize='unicode61 remove_diacritics 2');
CREATE TABLE links (
    source INTEGER NOT NULL REFERENCES evidence(rowid), target INTEGER NOT NULL REFERENCES evidence(rowid),
    PRIMARY KEY(source, target)
) WITHOUT ROWID;
CREATE INDEX inbound ON links(target, source);
PRAGMA foreign_keys = ON;
"""


class Store:
    def __init__(self, path, corpus):
        self.db = sqlite3.connect(str(path))
        self.path = path
        self.aliases = Aliases(corpus.aliases)
        self.active = [entry for entry in corpus.entries if entry.visibility == "active"]
        self.identities = {entry.id: index for index, entry in enumerate(self.active, 1)}
        self.db.executescript(SCHEMA)
        self.index_cost = self.build(corpus.relationships)

    def build(self, relationships):
        measurements = {}
        with self.db:
            start = time.perf_counter()
            self.db.executemany(
                "INSERT INTO evidence VALUES(?, ?, ?, ?, ?, ?, ?)",
                ((index, entry.id, entry.date, entry.title, entry.text, normalize(entry.title), normalize(entry.text))
                 for index, entry in enumerate(self.active, 1)),
            )
            measurements["evidence_ms"] = elapsed(start)
            start = time.perf_counter()
            self.db.executemany(
                "INSERT INTO facts(evidence, entity, predicate, value, state, starts, ends) VALUES(?, ?, ?, ?, ?, ?, ?)",
                ((index, fact.entity, fact.predicate, fact.value, fact.state, fact.start, fact.end)
                 for index, entry in enumerate(self.active, 1) for fact in entry.facts),
            )
            measurements["facts_ms"] = elapsed(start)
            start = time.perf_counter()
            self.db.executemany(
                "INSERT OR IGNORE INTO links VALUES(?, ?)",
                ((self.identities[left], self.identities[right]) for left, right in relationships
                 if left in self.identities and right in self.identities),
            )
            measurements["links_ms"] = elapsed(start)
        measurements.update(self.rebuild())
        return measurements

    def rebuild(self):
        measurements = {}
        for table in ("raw", "folded", "labels"):
            start = time.perf_counter()
            with self.db:
                self.db.execute(f"INSERT INTO {table}({table}) VALUES('rebuild')")
            measurements[f"{table}_ms"] = elapsed(start)
        self.db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        return measurements

    def index_sizes(self):
        try:
            objects = dict(self.db.execute("SELECT name, SUM(pgsize) FROM dbstat GROUP BY name"))
        except sqlite3.OperationalError:
            return {}
        return {
            "base_evidence_including_folded_text": sum(size for name, size in objects.items()
                if name in ("evidence", "sqlite_autoindex_evidence_1", "dates")),
            "raw": sum(size for name, size in objects.items() if name.startswith("raw_")),
            "folded": sum(size for name, size in objects.items() if name.startswith("folded_")),
            "structured": sum(size for name, size in objects.items()
                if name.startswith(("labels_", "fact_")) or name == "facts"),
            "relationships": objects.get("links", 0) + objects.get("inbound", 0),
        }

    def incremental_checks(self):
        # Transactional fictional lifecycle test: append, correct, forget, and
        # rebuild. The test row is erased before collecting quality metrics.
        record = "fictional-lifecycle-check"
        token = "glimmerzip"
        replaced = "kestralon"
        with self.db:
            started = time.perf_counter()
            index = self.db.execute(
                "INSERT INTO evidence(id,captured,title,body,fold_title,fold_body) VALUES(?,?,?,?,?,?)",
                (record, "2020-03-01", "", token, "", token),
            ).lastrowid
            self.db.execute("INSERT INTO raw(rowid,title,body) VALUES(?,?,?)", (index, "", token))
            self.db.execute("INSERT INTO folded(rowid,fold_title,fold_body) VALUES(?,?,?)", (index, "", token))
            fact = self.db.execute(
                "INSERT INTO facts(evidence,entity,predicate,value,state,starts,ends) VALUES(?,?,?,?,?,?,?)",
                (index, token, "goal", "sent", "completed", "2020-03-01", ""),
            ).lastrowid
            self.db.execute(
                "INSERT INTO labels(rowid,entity,predicate,value,state) VALUES(?,?,?,?,?)",
                (fact, token, "goal", "sent", "completed"),
            )
        append_ms = elapsed(started)
        assert self.can_find(token, index) and self.can_find(token, fact, "labels")

        started = time.perf_counter()
        with self.db:
            self.delete_text(index, token)
            self.db.execute("UPDATE evidence SET body=?, fold_body=? WHERE rowid=?", (replaced, replaced, index))
            self.db.execute("INSERT INTO raw(rowid,title,body) VALUES(?,?,?)", (index, "", replaced))
            self.db.execute("INSERT INTO folded(rowid,fold_title,fold_body) VALUES(?,?,?)", (index, "", replaced))
            self.db.execute(
                "INSERT INTO labels(labels,rowid,entity,predicate,value,state) VALUES('delete',?,?,?,?,?)",
                (fact, token, "goal", "sent", "completed"),
            )
            self.db.execute("UPDATE facts SET entity=?,value=?,state=? WHERE rowid=?", (replaced, "unsent", "negative", fact))
            self.db.execute(
                "INSERT INTO labels(rowid,entity,predicate,value,state) VALUES(?,?,?,?,?)",
                (fact, replaced, "goal", "unsent", "negative"),
            )
        correction_ms = elapsed(started)
        assert not self.can_find(token, index) and self.can_find(replaced, index)
        assert not self.can_find(token, fact, "labels") and self.can_find(replaced, fact, "labels")

        started = time.perf_counter()
        with self.db:
            self.delete_text(index, replaced)
            self.db.execute(
                "INSERT INTO labels(labels,rowid,entity,predicate,value,state) VALUES('delete',?,?,?,?,?)",
                (fact, replaced, "goal", "unsent", "negative"),
            )
            self.db.execute("DELETE FROM facts WHERE rowid=?", (fact,))
            self.db.execute("DELETE FROM evidence WHERE rowid=?", (index,))
        forget_ms = elapsed(started)
        assert not self.can_find(replaced, index) and not self.can_find(replaced, fact, "labels")
        rebuilt = self.rebuild()
        assert not self.can_find(token, index) and not self.can_find(replaced, index)
        assert not self.can_find(token, fact, "labels") and not self.can_find(replaced, fact, "labels")
        assert self.db.execute("PRAGMA quick_check").fetchone() == ("ok",)
        return {"append_ms": append_ms, "correction_ms": correction_ms, "forget_ms": forget_ms,
                "rebuild_ms": rebuilt, "checks_passed": 5}

    def delete_text(self, index, text):
        self.db.execute("INSERT INTO raw(raw,rowid,title,body) VALUES('delete',?,?,?)", (index, "", text))
        self.db.execute(
            "INSERT INTO folded(folded,rowid,fold_title,fold_body) VALUES('delete',?,?,?)", (index, "", text)
        )

    def can_find(self, text, index, table="raw"):
        tables = ("raw", "folded") if table == "raw" else (table,)
        return any(self.db.execute(
            f"SELECT rowid FROM {name} WHERE {name} MATCH ? AND rowid=?", (text, index)
        ).fetchone() is not None for name in tables)

    def query(self, question, config, *, include_candidates=False):
        raw_tokens = words(question.text)
        if not raw_tokens:
            return ([], []) if include_candidates else []
        clean_tokens = words(normalize(question.text)) if config.normalized else raw_tokens
        meaningful = list(dict.fromkeys(word for word in clean_tokens if word not in STOP)) or clean_tokens
        terms = meaningful[:10]
        query = self.expression(raw_tokens, terms, question, config)
        window, window_args = self.date_filter(question, config)
        lexical = [] if config.structured == "only" else self.lexical(config, query, window, window_args)
        structured = (self.structured(config, question, terms, window, window_args)
                      if config.structured in ("rrf", "only") else [])
        if config.structured == "only":
            ranked = structured[:config.pool]
        elif config.structured == "rrf":
            ranked = fuse(lexical, structured, config.pool)
        else:
            ranked = lexical
        if config.recency and ranked:
            ranked = reweight_recency(ranked, self.active, question, config)
        if config.graph and ranked:
            ranked = self.expand(ranked, window, window_args, config.pool)
        if config.diversity and ranked:
            ranked = self.diversify(ranked, config)
        abstained = config.abstain and ranked and not self.enough_support(ranked, terms, clean_tokens, config)
        candidates = ([self.active[rowid - 1].id for rowid in ranked[:config.limit]]
                      if not abstained or include_candidates else [])
        returned = [] if abstained else candidates
        return (candidates, returned) if include_candidates else returned

    def expression(self, all_tokens, terms, question, config):
        if config.method == "journal":
            terms = [quote((token,)) for token in all_tokens]
            return "body : (" + " AND ".join(terms[:-1] + [terms[-1] + "*"]) + ")"
        if config.method == "exact":
            return quote(all_tokens)
        weighted_terms = [quote((token,)) for token in terms]
        if config.phrase and len(terms) > 1:
            bigrams = [quote(pair) for pair in zip(terms, terms[1:])]
            # BM25 receives additional credit for matching adjacent words while
            # individual token retrieval remains available.
            weighted_terms.extend(bigrams[:6])
        if config.prefix and len(terms[-1]) >= 3:
            weighted_terms[-1] += "*"
        if config.alias:
            weighted_terms.extend(self.aliases.lookup(words(question.text), config.normalized))
        return " OR ".join(dict.fromkeys(weighted_terms))

    @staticmethod
    def date_filter(question, config):
        if not config.window:
            return "", ()
        bounds = ((">=", question.since), ("<=", question.until), ("<=", question.as_of))
        return (
            "".join(f" AND e.captured {operator} ?" for operator, value in bounds if value),
            tuple(value for _, value in bounds if value),
        )

    def lexical(self, config, query, window, window_args):
        table = "folded" if config.normalized else "raw"
        rank = f"bm25({table}, {config.weight}, 1)"
        if config.method in ("journal", "fts", "exact"):
            order = "e.captured DESC, e.rowid DESC"
        elif config.structured == "boost":
            order = f"{rank} - 0.8 * EXISTS(SELECT 1 FROM facts f WHERE f.evidence=e.rowid), e.rowid"
        else:
            order = f"{rank}, e.rowid"
        rows = self.db.execute(
            f"SELECT e.rowid FROM {table} JOIN evidence e ON e.rowid={table}.rowid "
            f"WHERE {table} MATCH ?{window} ORDER BY {order} LIMIT ?",
            (query, *window_args, config.pool),
        )
        return [rowid for rowid, in rows]

    def structured(self, config, question, terms, window, window_args):
        if config.metadata and question.entity and question.predicate:
            temporal_clause = ""
            temporal_args = ()
            if question.as_of:
                temporal_clause = " AND f.starts <= ? AND (f.ends='' OR f.ends>?)"
                temporal_args = (question.as_of, question.as_of)
            rows = self.db.execute(
                "SELECT f.evidence FROM facts f JOIN evidence e ON e.rowid=f.evidence "
                "WHERE f.entity=? AND f.predicate=?" + window + temporal_clause +
                " ORDER BY f.starts DESC, e.captured DESC, f.rowid LIMIT ?",
                (question.entity, question.predicate, *window_args, *temporal_args, config.pool),
            )
        else:
            query = " OR ".join(quote((term,)) for term in terms)
            rows = self.db.execute(
                "SELECT f.evidence FROM labels JOIN facts f ON labels.rowid=f.rowid "
                "JOIN evidence e ON e.rowid=f.evidence WHERE labels MATCH ?" + window +
                " ORDER BY bm25(labels, 2.5, 1.2, 1, 0.3), f.rowid LIMIT ?",
                (query, *window_args, config.pool),
            )
        return list(dict.fromkeys(rowid for rowid, in rows))

    def expand(self, ranked, window, args, pool):
        # One hop from four seeds, at most two linked passages per seed.
        scores = {rowid: 1 / (position + 1) for position, rowid in enumerate(ranked)}
        for position, source in enumerate(ranked[:4]):
            neighbors = self.db.execute(
                "SELECT e.rowid FROM (SELECT target AS neighbor FROM links WHERE source=? "
                "UNION SELECT source AS neighbor FROM links WHERE target=?) l "
                "JOIN evidence e ON e.rowid=l.neighbor WHERE 1=1" + window + " ORDER BY e.rowid LIMIT 2",
                (source, source, *args),
            )
            for rowid, in neighbors:
                scores[rowid] = scores.get(rowid, 0) + 0.20 / (position + 1)
        return sorted(scores, key=lambda rowid: (-scores[rowid], rowid))[:pool]

    def diversity_tokens(self, rowid, config):
        passage = self.active[rowid - 1].text
        return set(words(normalize(passage) if config.normalized else passage)) - STOP

    def diversify(self, ranked, config):
        pool = ranked[:30]
        tokens = {rowid: self.diversity_tokens(rowid, config) for rowid in pool}
        relevance = {rowid: 1 - index / len(pool) for index, rowid in enumerate(pool)}
        max_overlap = defaultdict(float)
        selected = []
        while pool and len(selected) < config.limit:
            rowid = max(pool, key=lambda hit: ((1 - config.diversity) * relevance[hit] -
                                              config.diversity * max_overlap[hit], -hit))
            pool.remove(rowid)
            selected.append(rowid)
            for option in pool:
                overlap = len(tokens[rowid] & tokens[option]) / max(1, len(tokens[rowid] | tokens[option]))
                max_overlap[option] = max(max_overlap[option], overlap)
        return selected

    def enough_support(self, ranked, terms, raw_tokens, config):
        query_words = set(terms)
        alternatives = self.aliases.lookup(raw_tokens, config.normalized) if config.alias else ()
        for rowid in ranked[:3]:
            entry = self.active[rowid - 1]
            candidate = f"{entry.title} {entry.text}"
            candidate = normalize(candidate) if config.normalized else candidate
            candidate_terms = set(words(candidate))
            if any(set(words(expansion)) <= candidate_terms for expansion in alternatives if len(words(expansion)) > 1):
                # Treat equivalent names as covered. Check the non-name query
                # content separately so a shared project alone cannot abstain.
                query_specific = query_words - {word for form in alternatives for word in words(form)}
                if not query_specific or len(query_specific & candidate_terms) / len(query_specific) >= config.abstain:
                    return True
            if len(query_words & candidate_terms) / len(query_words) >= config.abstain:
                return True
        return False


def fuse(lexical, structured, limit):
    scores = defaultdict(float)
    for ranking in (lexical, structured):
        for position, rowid in enumerate(ranking, 1):
            scores[rowid] += 1 / (40 + position)
    return sorted(scores, key=lambda rowid: (-scores[rowid], rowid))[:limit]


def reweight_recency(ranked, entries, question, config):
    anchor = date.fromisoformat(question.as_of or question.until) if config.window and (question.as_of or question.until) else (
        max(date.fromisoformat(entries[rowid - 1].date) for rowid in ranked)
    )
    scores = {}
    for position, rowid in enumerate(ranked):
        days_old = max((anchor - date.fromisoformat(entries[rowid - 1].date)) / timedelta(days=1), 0)
        scores[rowid] = (1 - config.recency) * (1 - position / len(ranked)) + config.recency * (1 / (1 + days_old / 180))
    return sorted(scores, key=lambda rowid: (-scores[rowid], rowid))


def elapsed(start):
    return round((time.perf_counter() - start) * 1000, 5)
