"""Deterministic, fictional-only journal and independently specified evidence labels."""

from dataclasses import dataclass, field
from datetime import date, timedelta
from itertools import product
import json
from pathlib import Path
import random
from typing import Dict, List, Tuple


@dataclass(frozen=True)
class Fact:
    entity: str
    predicate: str
    value: str = ""
    state: str = ""
    start: str = ""
    end: str = ""


@dataclass(frozen=True)
class Entry:
    id: str
    date: str
    title: str
    text: str
    language: str
    visibility: str = "active"
    facts: Tuple[Fact, ...] = ()


@dataclass(frozen=True)
class Question:
    id: str
    language: str
    category: str
    text: str
    expected: Tuple[str, ...]
    groups: Tuple[Tuple[str, ...], ...] = ()
    forbidden: Tuple[str, ...] = ()
    as_of: str = ""
    since: str = ""
    until: str = ""
    entity: str = ""
    predicate: str = ""
    answer: str = ""
    scenario: str = ""
    story_family: str = ""
    context: str = ""
    template_slot: str = ""
    obsolete: Tuple[str, ...] = ()
    wrong_person: Tuple[str, ...] = ()


@dataclass
class Corpus:
    entries: List[Entry] = field(default_factory=list)
    questions: List[Question] = field(default_factory=list)
    aliases: Dict[str, List[str]] = field(default_factory=dict)
    relationships: List[Tuple[str, str]] = field(default_factory=list)
    facts: int = 0
    background_facts: int = 0
    origin: str = "generated"


# A seed belongs to a single split. Templates, character pools, project vocabulary
# and scenario ordering change across the splits. Scaling a seed extends its history.
SEEDS = {
    7619: "preflight",
    3091: "development",
    1741: "validation",
    5843: "heldout",
    9427: "heldout",
}

IDENTITIES = {
    "preflight": (
        "Amy Daya Finn Kiran Nora Rumi".split(),
        "Cloudridge Deerfield Goldhaven Ivybank Lacewood".split(),
        "Cedar Kite Longleaf Nightfall Poppyseed".split(),
    ),
    "development": (
        "Alina Dev Ishan Meera Noah Zoya".split(),
        "Bellwood Fenwick Highmere Pinewick Rosehill".split(),
        "Juniper Marmot Parasol Starlight Tessera".split(),
    ),
    "validation": (
        "Aarav Elina Kabir Laila Omar Sana".split(),
        "Birchmere Dawnridge Fairwater Holloway Windmere".split(),
        "Aster Copper Finch Silversand Vermilion".split(),
    ),
    "heldout": (
        "Anya Farah Hana Ishita Nikhil Tara Vivek Yasmin".split(),
        "Alderbank Brackenfield Emberbrook Grayshore Kestrelfield Sedgewick".split(),
        "Blueglen Driftmark Glasswing Moonseed Orchardlight Willowcross".split(),
    ),
}

SECOND_HELDOUT_IDENTITIES = (
    "Aadi Disha Harun Ila Jai Karina Nira Samir".split(),
    "Ashfield Cliffside Glenhaven Hazelwick Meadowgate Rowanmere".split(),
    "Beacon Bayleaf Hummingbird Mica Raincrest Silkfern".split(),
)


CONTEXTS = (
    # Context, everyday object, task, preferred alternatives, status of the partial attempt.
    ("student", "lab notebook", "submit the assignment", "early lectures", "late tutorials", "figures"),
    ("professional", "handoff memo", "ship the revision", "desk review", "walking debrief", "checklist"),
    ("freelancer", "client board", "deliver the draft", "flat quotes", "hourly estimates", "sketches"),
    ("creative", "portfolio sheet", "finish the artwork", "paper prints", "digital proofs", "rough cut"),
    ("learning", "practice log", "finish the course", "video lessons", "written notes", "first module"),
    ("application", "job tracker", "send the application", "remote roles", "local teams", "cover letter"),
    ("family", "album box", "scan the photographs", "group calls", "short messages", "first envelope"),
    ("friendship", "shared calendar", "confirm the meeting", "weekend coffee", "weekday walks", "venue shortlist"),
    ("travel", "route map", "book the journey", "night buses", "morning trains", "outbound leg"),
    ("exercise", "training page", "finish the programme", "outdoor runs", "pool sessions", "first week"),
    ("savings", "household ledger", "reach the savings target", "monthly transfers", "weekly deposits", "first deposit"),
    ("routine", "kitchen schedule", "finish the reset", "quiet mornings", "screen-free evenings", "first two days"),
)

# Paths are stated as passages below so that query text and evidence IDs can be
# authored separately. Local and English spellings are retained in the corpus.
OBJECT_ALIASES = {
    "application": ["application", "applikaishan", "applicashun"],
    "assignment": ["assignment", "asignment", "assignmnt"],
    "programme": ["programme", "program", "prograam"],
    "photographs": ["photographs", "photos", "tasveerein"],
    "journey": ["journey", "safar"],
    "meeting": ["meeting", "mulaqat"],
    "draft": ["draft", "draaft"],
    "assignment tracker": ["assignment tracker", "lab notebook"],
    "debrief": ["debrief", "handoff"],
    "postpone": ["postpone", "delay", "taalna", "tala"],
    "finished": ["finished", "complete", "completed", "khatam", "ho gaya"],
    "abandoned": ["abandoned", "dropped", "chhod diya", "chor diya"],
}

FILLERS = {
    "en": (
        "The kettle clicked twice before I remembered the cup beside the window.",
        "Somebody left an umbrella by the stairs. It was still there after dinner.",
        "It rained in uneven bursts all afternoon and the pavement dried in patches.",
        "Found a crumpled bus ticket inside the book I took from the shelf.",
        "The bakery had run out of rye, so I brought home pears and a small loaf.",
        "At the library I moved to a quieter table next to the cart of returns.",
        "The radio cut out on the bridge. I rolled the window down for the rest of the ride.",
        "I folded the laundry after dinner and put the loose receipts in a jam jar.",
        "Couldn't settle into a rhythm today. I opened three tabs and read none of them.",
        "I felt wrung out by noon. An hour outside made the evening feel possible again.",
        "My aunt left a short voicemail about a parcel she might bring next month.",
        "Wrote a rough budget on the back of a grocery list and shut the notebook.",
        "Had a better stretch after lunch, then lost the thread when the neighbour knocked.",
        "An old classmate waved from across the road and kept walking towards the station.",
        "Took the long route around the playing field until the wind picked up.",
        "A late delivery changed the afternoon. I ate the leftovers standing up.",
        "Shaky morning and a calmer evening. Both feelings are true.",
        "I wanted to start early and watched the shadows move across the wall instead.",
    ),
    "hi": (
        "Subah chai banayi, cup window ke paas hi reh gaya tha.",
        "Station tak last bus late thi aur thodi barish bhi hui.",
        "Pichle hafte wali kitab aaj shelf se nikali. Andar ek purana ticket tha.",
        "Aaj kuch bhi productive nahi hua. Bas tabs khol kar band kar diye.",
        "Kal ghar se phone aya tha. Agle mahine shayad koi packet bheje.",
        "Dopahar ke baad thoda better laga. Shaam ko walk ke liye nikli.",
        "Dukaan mein bread khatam thi toh seb aur dahi le aaya.",
        "Kal kuch kaam karunga socha tha par subah aankh late khuli.",
        "Half hour padh liya. Darwaze ki bell baji aur focus fir gaya.",
        "Fees ka hisab rough page par likha, abhi paise transfer nahi kiye.",
        "Excited bhi tha aur thoda ghabra bhi raha tha. Dono saath mein.",
        "Purane dost se raste mein achanak mulaqat hui. Do minute baat ki.",
        "Baarish mein balcony ki kursi geeli ho gayi. Raat ko andar rakhi.",
        "Taiyaar hona tha par nahi hua. Ab shaam ka khana bana rahi hoon.",
        "Kal exercise ki thi. Aaj pair heavy hain, halki walk karungi.",
        "Office mein shor tha isliye lunch ke baad library chala gaya.",
        "Subah mail dekhi. Koi jawaab aaya hoga laga par sirf receipt thi.",
        "Pichle hafte jo drawer start kiya tha wo aaj sort hua.",
    ),
}


SPLIT_FILLERS = {
    "validation": {
        "en": (
            "The ceiling fan needed oil. For an hour the room smelled of soap and sawdust.",
            "A cousin left a parcel next to the staircase without ringing the bell.",
            "I copied the soup recipe on the side of an empty tea box.",
            "The streetlights came on one at a time. I sat on the front step to watch.",
            "My legs were stiff this morning. I turned back before the second hill.",
            "An invoice reminder caught me halfway through sorting the winter clothes.",
            "The old playlist helped with the bus ride home. I skipped the loud songs.",
            "No concentration after ten. I rested, ate something, and felt steadier by evening.",
            "Last month's grocery totals were uneven. Put the slips in order this time.",
            "My brother has a spare plant stand. We might try moving it when I visit.",
            "The meeting ended early. I stayed to carry chairs back into the cupboard.",
            "The laundry went out just in time for the wind to pick up.",
        ),
        "hi": (
            "Aangan ki light phir kharab thi. Staircase se phone ki torch le kar utri.",
            "Daal ke packet par recipe mili. Is baar mirchi thodi kam daali.",
            "Bus stop par bheed thi toh agla chakkar pakda. Ghar aram se pahuche.",
            "Bhai ne purane plant stand ki photo bheji. Socha weekend pe dekhun.",
            "Aaj thakan itni thi ki kapde fold karne ke baad hi let gayi.",
            "Kal nahin jaa paya tha. Subah do gali paidal chala aur fir laut aaya.",
            "Thode receipts mile. Kharche jot liye par baki hisab kal karungi.",
            "Aunty ne dabba gate ke paas rakh diya tha. Bell suni hi nahi.",
            "Dhoop nikli toh chhat par chai le gayi. Neeche ka shor kam sunai diya.",
            "Kaafi din baad purana playlist lagaaya aur saare loud gaane skip kar diye.",
            "Sab jaa chuke the. Kursiyan cupboard mein wapas rakhne ruki.",
            "Do minute ki baat ke liye phone uthaya tha. Puri shaam nikal gayi.",
        ),
    },
    "heldout": {
        "en": (
            "The signal was out by the level crossing. Everyone waited with their engines off.",
            "Spotted a line of crocuses against the fence. They were open by the time I came back.",
            "Held onto too many shopping bags and dropped an orange outside the lift.",
            "I had a headache through the morning. It eased as soon as I stopped scrolling and got some air.",
            "My uncle wants his old suitcase back before the trip. It has my station papers inside.",
            "Walked home from the river, with shoes damp where the stepping stones had sunk.",
            "The card reader was down, so we took turns counting change for lunch.",
            "The neighbour's child sent over a drawing with a swan and two suns.",
            "I kept putting off the call. By the time I dialled, the shop had closed.",
            "The tomatoes went soft before I remembered them. Used the rest for sauce.",
            "Someone was practising scales upstairs. After a while they got the last note right.",
            "Went to bed early. Woke before the alarm and finished a few pages in the kitchen.",
        ),
        "hi": (
            "Railway crossing par signal bandh tha. Sab gaadi bandh karke wait kar rahe the.",
            "Lift ke paas santara gir gaya, bags thode zyada utha liye the.",
            "Pehle sar bhaari tha. Phone side mein rakha toh thoda halka laga.",
            "Chacha ko safar se pehle purana suitcase chahiye. Tickets usi mein rakhe hain.",
            "Nadi ke paas pathar paani mein doob gaye the. Jootey geele ho gaye.",
            "Card machine nahi chal rahi thi. Lunch ke liye sikke jama karne pade.",
            "Bagal ke bacche ki drawing aayi. Usme do suraj aur ek bada safed pakshi tha.",
            "Shop ko call karne mein der ho gayi. Jab try kiya shutter gir chuka tha.",
            "Alarm ke pehle uth gayi. Kitchen mein kuch panne aaram se padh liye.",
            "Paudhe ke paas naya phool tha. Shaam tak uske patte khul gaye.",
            "Upar koi sargam practice kar raha tha. Aakhri sur ab theek lag raha tha.",
            "Tamatar naram ho gaye, bache hue waalon se sauce bana li.",
        ),
    },
}


def story_text(language, split, actor, locality, project, context, completed, typo):
    _, prop, task, old, new, part = context
    if split == "heldout" and language == "hi":
        return [
            f"{locality} se wapas aaye toh {actor} ke saath {project} ka {prop} mila. Us waqt mujhe {old} suit karta tha.",
            f"{project} sirf dimag mein hai. Kal {task} ho sakta hai, aaj kuch promise nahi kar rahi.",
            f"{project} mein haath lagaya. Bas {part} bana, {task} abhi pending hai.",
            f"{locality} wali list par {project} ke saamne done likh diya: {task}.",
            f"Ruk, {project} ki tick hatao. Jo likha tha woh ulta tha. {task} nahi hua.",
            f"Kaafi din baad {project} ka tareeqa badla: {old} se {new} par aa gaye.",
            f"Apne {project} ka update nahi. Doosri team ke ek bande ki success {actor} bata raha tha.",
            (f"{typo} ko {locality} jaa kar dobara uthaya. Is dafa {task} sach mein ho gaya." if completed else
             f"{typo} ke liye {locality} laut kar try kiya, phir rehne diya. {task} adhoora hai."),
            (f"Purani diary dekh kar yaad aaya, {locality} ka {typo} aakhir nipat gaya tha." if completed else
             f"Ab mudkar dekhti hoon toh {typo} wahi ruk gaya tha. Kaam ko dobara nahi chheda."),
        ]
    if split == "heldout":
        return [
            f"{actor} brought my {project} {prop} back from {locality}. At the time I always opted for {old}.",
            f"There's a chance of making a start on {project}: {task}, maybe tomorrow. Nothing is booked.",
            f"A small bit of {project} moved this week: {part}. The plan to {task} can wait.",
            f"I crossed out the outstanding line on the {locality} page: {project}, {task}.",
            f"The check mark on {project} was premature. Strike it out; I did not {task}.",
            f"An adjustment in how I handle {project} this month: {new} takes the place of {old}.",
            f"Good news reached me second-hand from {actor}. It was their colleague's {project} milestone.",
            (f"After leaving {typo} alone for weeks I returned to {locality} and did manage to {task}." if completed else
             f"I gave {typo} another go in {locality}, boxed it up, and will leave it there. I did not {task}."),
            (f"Flipped back to the {locality} pages: I remember getting {typo} over the line after all." if completed else
             f"The {locality} pages reminded me that I had left {typo} unfinished, even after going back."),
        ]

    if split == "validation" and language == "hi":
        return [
            f"Peheli baar {project} ka {prop} {actor} ne {locality} mein dikhaya. Tab {old} zyada jamta tha.",
            f"Dekhen, kal {project} ke liye {task} karne ka time milega ya nahi.",
            f"List par {project} ka {part} tick kiya. {task} wala kaam baad ke liye rakh diya.",
            f"Aaj {locality} se aakar {project} mein {task} kar diya likh diya.",
            f"Naya note: {project} mein actually {task} nahi kiya. Purani line kaat do.",
            f"{project} ko ab {new} ke saath handle karti hoon. {old} se kaafi time kaam kiya tha.",
            f"Aaj {actor} se suna, par {project} wala kaam mere liye nahi tha. Unke colleague ka tha.",
            (f"{locality} mein phir se {typo} sambhala. Aakhir {task} kar diya." if completed else
             f"Kaafi din baad {locality} mein {typo} dekha. Kuch nahi bana toh ise taal kar phir band kar diya."),
            (f"{typo} ka page palta toh yaad aaya ki {locality} mein poora kar liya tha." if completed else
             f"{typo} ko chhode kaafi mahine ho gaye the; theek karna baaki reh gaya."),
        ]
    if split == "validation":
        return [
            f"I met {actor} at {locality} and took home the {prop} for {project}. My ordinary choice was {old}.",
            f"Tomorrow might be the first free slot to {task} on {project}. I'll see when I get there.",
            f"The {part} is on paper for {project}. There are extra steps before I can {task}.",
            f"Under {project} in the {locality} log I wrote that I did manage to {task}.",
            f"Leaving an amendment for {project}: I was mistaken about the previous check. I did not {task}.",
            f"The old way, {old}, held for a while. Now I'm working on {project} with {new}.",
            f"I was only passing along news from {actor}: the good {project} outcome belonged to someone on their team.",
            (f"Back at {locality} I took {typo} off the shelf and was able to {task} at last." if completed else
             f"I returned to {typo} in {locality} then gave it up for good; I never did manage to {task}."),
            (f"Later note about {typo}: it was a long route, but I got it done while at {locality}." if completed else
             f"Looking through an old note on {typo}, I remember the feeling of leaving half the work behind."),
        ]
    if language == "hi":
        stages = [
            f"{locality} mein {actor} ne {project} ka {prop} khola. Mujhe {old} pasand hai.",
            f"{project} ke liye kal {task} karunga. Shayad, abhi pakka nahi.",
            f"{project} ka {part} ho gaya. Baaki {task} karna tha par nahi kiya.",
            f"{locality} wala {project}: {task} complete ho gaya.",
            f"Kal wali line galat thi. {project} ka kaam nahi hua; maine {task} nahi kiya.",
            f"Ab {project} ke liye {new} choose karti hoon. {old} pehle theek lagta tha.",
            f"{actor} ne bola kisi aur ka {project} finally chal gaya. Mera nahi.",
            f"{locality} ka {typo} roj atak raha tha. Is baar {task} khatam hua." if completed else
            f"{locality} ka {typo} phir chalu kiya, do din baad chhod diya. {task} nahi hua.",
            f"{locality} ko yaad karte hue: {typo} ka mera kaam aakhir poora hua." if completed else
            f"Mahine baad bhi yaad hai, {typo} ko maine band kiya tha. Kaam adhoora tha.",
        ]
    else:
        stages = [
            f"Opened the {project} {prop} with {actor} in {locality}. I'd choose {old} whenever possible.",
            f"I may {task} for {project} tomorrow, if I can clear the backlog.",
            f"Only the {part} for {project} is done. I meant to {task}, but didn't.",
            f"Ticked off {project} in {locality}. Managed to {task}.",
            f"Correcting yesterday's {project} note. I did not {task}. The first version was wrong.",
            f"I have switched to {new} for {project}. {old.capitalize()} fit the old routine.",
            f"{actor} told me somebody else had finished {project}. I still had mine on my desk.",
            f"Back in {locality}, I finally managed to {task} for {typo}." if completed else
            f"I picked up {typo} again in {locality}, then dropped it. I didn't {task}.",
            f"Looking back at {locality}, my own {typo} work got over the line." if completed else
            f"Months later I still remember shelving {typo}; I left that work unfinished.",
        ]
    return stages


def prompts(language, split, locality, project, actor, prop, task):
    # Each split uses deliberately distinct question frames. A few literal lookup
    # prompts are short by design to emulate the ordinary search box.
    if language == "hi":
        if split == "heldout":
            return (
                f"{project} {prop}", f"{project} ka ab kaunsa tareeqa chalta hai?",
                f"Switch hone se pehle {project} mein apni pasand kya thi?",
                f"{locality} ke {project} ko anjaam tak le gaye ya adhoora chhod diya?",
                f"{project} ko rokne aur fir chalu karne ka poora kissa kahan likha?",
                f"Asli {project} entry mein poora hone wali baat palat di thi?",
                f"{project} {task} agle din pakka tha kya?", f"{actor} ke alawa kiski baat thi {project} mein?",
            )
        if split == "validation":
            return (
                f"{actor} {project} {prop}", f"{project} ab kis mode mein?",
                f"{project} ki sabse pehli choice dikhana", f"Ant mein {project} ka kya hua?",
                f"Pehle aur baad ke {project} notes laao", f"{project} mein kaunsi baat sahi ki gayi?",
                f"{project} shayad kal wala note", f"Dusre insan ka {project} wala record",
            )
        return (
            f"{locality} {project} {prop}", f"Nayi preference {project}?", f"{project} purani preference",
            f"{project} khatam hua?", f"Alag alag mahine mein {project} ka kya hua?",
            f"{project} galat line theek ki", f"{project} kal mumkin tha?", f"{actor} ne {project} ke baare mein kya bola?",
        )
    if split == "heldout":
        return (
            f"{project} {prop}", f"If I picked a way of doing {project} now, what would it be?",
            f"Before the switch, what was my first choice on {project}?",
            f"Did my work on {project} at {locality} make it across the finish line?",
            f"Piece together how {project} progressed and where it landed.",
            f"Which {project} report walked back the original success claim?",
            f"Was it settled whether I would {task} for {project} the next day?",
            f"Who did the other success on {project} actually concern?",
        )
    if split == "validation":
        return (
            f"{actor} {project} {prop}", f"Show my latest {project} preference.",
            f"What did I like at the start of {project}?", f"Where did things end up with {project}?",
            f"Take me through the early attempt and outcome for {project}.",
            f"What got corrected in my {project} report?", f"Find the tentative {project} intention.",
            f"Find the report about someone else's {project} result.",
        )
    return (
        f"{locality} {project} {prop}", f"What works best now for {project}?",
        f"Retrieve the old choice for {project}.", f"Did I eventually wrap up {project}?",
        f"Show the stages of {project} across the months.", f"Find my correction to {project}.",
        f"Find when I might do the {project} work.", f"What did {actor} hear about {project}?",
    )


def generate(seed, size):
    split = SEEDS[seed]
    style = "development" if split == "preflight" else split
    rng = random.Random(seed)
    entries = Corpus()
    entries.aliases.update((name, list(forms)) for name, forms in OBJECT_ALIASES.items())
    names, localities, projects = SECOND_HELDOUT_IDENTITIES if seed == 9427 else IDENTITIES[split]
    settings = list(product(names, localities, projects))
    rng.shuffle(settings)
    epoch = date(2017, 1, 1)
    scenario_count = min(size // 22, 144, len(settings))
    context_order = list(CONTEXTS)
    rng.shuffle(context_order)
    for number, (actor, locality, label) in enumerate(settings[:scenario_count]):
        prefix = f"s{seed}-h{number:03}"
        language = "hi" if number % 2 else "en"
        context = context_order[number % len(context_order)]
        _, prop, task, old, new, part = context
        variant = ("annex", "workshop", "field", "trail", "studio", "bridge", "club", "corner")[names.index(actor)]
        # Each recurring label is reused across people and across settings. The
        # local nickname is unique and only indexed when one adds the alias table.
        project = f"{label} {locality} {variant}"
        nickname = f"{label.lower()}{locality.lower()} {variant}"
        typo = nickname.replace("oo", "u") if language == "hi" and "oo" in nickname else nickname
        entries.aliases[project] = list(dict.fromkeys((project, nickname, typo)))
        start = rng.randrange(0, 2_900)
        dates = [
            (epoch + timedelta(days=start + offset)).isoformat()
            for offset in (0, 9, 36, 84, 85, 173, 202, 255, 435, 450, 460, 388)
        ]
        completed = number % 4 < 2
        hidden = ("forgotten", "excluded", "pre_reset", "deleted")[(number // 2) % 4]
        privacy_prop = f"{locality} {variant} {('parcel label', 'postcard code', 'locker sticker')[number % 3]}"
        lines = story_text(language, style, actor, locality, project, context, completed, typo)
        lines.extend((
            f"{privacy_prop} was filed for {project}." if language == "en" else
            f"{project} ka {privacy_prop} yahan rakha tha.",
            (f"{actor} from the other {locality} team kept their own {project} in an envelope." if language == "en" else
             f"Doosri {locality} team mein bhi ek {actor} hai, unka {project} lifaafe mein tha."),
            f"One year from the first meeting, we revisited {label} at a different site.",
        ))
        facts = [
            (Fact(project, "preference", old, "explicit", dates[0], dates[5]),),
            (Fact(project, "goal", task, "uncertain", dates[1]),),
            (Fact(project, "goal", part, "partial", dates[2]),),
            (Fact(project, "goal", task, "completed", dates[3]),),
            (Fact(project, "goal", task, "negative", dates[4]),),
            (Fact(project, "preference", new, "explicit", dates[5]),),
            (Fact(project, "goal", task, "third_party", dates[6]),),
            (Fact(project, "goal", task, "completed" if completed else "abandoned", dates[7]),),
            (Fact(project, "goal", task, "completed" if completed else "abandoned", dates[7]),),
            (Fact(project, "reference", privacy_prop, "explicit", dates[9]),),
            (Fact(f"other {project}", "preference", prop, "explicit", dates[10]),),
            (),
        ]
        visibility = ("active", "active", "active", "superseded", "active", "active", "active", "active", "active",
                      hidden, "active", "active")
        refs = tuple(f"{prefix}-{offset}" for offset in range(len(lines)))
        for offset, (day, passage, labels, access) in enumerate(zip(dates, lines, facts, visibility)):
            title = (("Scratchpad", "Late note", "After lunch", "Check-in") if language == "en" else
                     ("Rough page", "Shaam", "Aaj", "Chhota note"))[(number + offset) % 4]
            entries.entries.append(Entry(refs[offset], day, title, passage, language, access, labels))
        entries.relationships.extend((refs[left], refs[right]) for left, right in (
            (0, 1), (1, 2), (2, 4), (3, 4), (4, 7), (5, 7), (7, 8), (8, 9),
        ))
        qs = prompts(language, style, locality, project, actor, prop, task)
        followup_frames = {
            "development": (
                f"{actor} {locality} {project} {prop}",
                f"Find the incomplete first attempt on {project}.",
                f"Who signed the final receipt for {project}?",
                f"Mera {actor} {locality} {project} {prop}",
                f"{project} ka pehla adhura try kahan likha?",
                f"{project} ki final receipt par kiske sign the?",
            ),
            "validation": (
                f"My copy of the {project} {prop} from {actor}",
                f"Find the {project} note where some steps were left for later.",
                f"Which building number was assigned to {project}?",
                f"Apne {project} ka {prop} {actor} se",
                f"{project} mein kya baaki reh gaya tha?",
                f"{project} ko kaunsa building number mila tha?",
            ),
            "heldout": (
                f"Which {prop} did the {actor} I know bring back for my {project}?",
                f"Where did I record doing only a fraction of the work on {project}?",
                f"Which postal service carried the final parcel for {project}?",
                f"Mere {project} ka {prop} pehchaan wale {actor} se kahan mila?",
                f"{project} ko koshish karke bhi kuch hissa hi ban paya?",
                f"{project} ka aakhri parcel kaun si courier se gaya?",
            ),
        }
        identity, paraphrase, no_answer = followup_frames[style][3:] if language == "hi" else followup_frames[style][:3]
        # Calendar intervals come from the fictional planning horizon, not the
        # exact dates of the answer passages. They are also visible in the prompt.
        began = epoch + timedelta(days=start)
        month_anchor = began.replace(day=1)
        current_as_of = (month_anchor + timedelta(days=480)).isoformat()
        old_as_of = (month_anchor + timedelta(days=72)).isoformat()
        review_since = (month_anchor + timedelta(days=205)).isoformat()
        first_review = (month_anchor + timedelta(days=20)).isoformat()
        end_review = (month_anchor + timedelta(days=490)).isoformat()
        intention_until = (month_anchor + timedelta(days=78)).isoformat()

        def dated(query, bounds):
            timing = ", ".join(bounds)
            return f"{query} ({timing})"

        final_answer = ((7, 8),)
        question_specs = (
            ("exact", qs[0], ((0,),), (10,), "", "", "", "", "", prop),
            ("current", dated(qs[1], [current_as_of]), ((5,),), (0, 10), current_as_of, "", "", project, "preference", new),
            ("historical", dated(qs[2], [old_as_of]), ((0,),), (5, 10), old_as_of, "", "", project, "preference", old),
            ("completion", dated(qs[3], [review_since + " onwards"]), final_answer, (2, 3, 6), "", review_since, "", project, "goal",
             "completed on " + dates[7] if completed else "abandoned and unfinished"),
            ("multi_entry", dated(qs[4], [first_review, end_review]), ((2,), (4,), (7, 8)), (3, 6), "", first_review, end_review, project, "goal",
             f"{part} only; earlier completion claim corrected; then " + ("completed" if completed else "abandoned")),
            ("correction", qs[5], ((4,),), (3, 6), "", "", "", project, "goal", f"did not {task}"),
            ("uncertainty", dated(qs[6], ["by " + intention_until]), ((1,),), (2, 3, 6), "", "", intention_until, "", "", f"possibly {task}, no commitment"),
            ("third_party", qs[7], ((6,),), (3, 7, 8), "", "", "", "", "", f"a third party reported by {actor}"),
            (hidden, privacy_prop, (), (9,), "", "", "", "", "", ""),
            ("identity", identity, ((0,),), (10,), "", "", "", "", "", prop),
            ("paraphrase", paraphrase, ((2,),), (6, 7, 8), "", "", "", "", "", f"only the {part}"),
            ("unanswerable", no_answer, (), (), "", "", "", "", "", ""),
        )
        for offset, spec in enumerate(question_specs):
            category, query, groups, forbidden, as_of, since, until, entity, predicate, answer = spec
            groups = tuple(tuple(refs[index] for index in group) for group in groups)
            expected = tuple(sorted({ref for group in groups for ref in group}))
            entries.questions.append(Question(
                f"{prefix}-q{offset}", language, category, query, expected, groups,
                tuple(refs[index] for index in forbidden), as_of, since, until, entity, predicate, answer,
                scenario=prefix, story_family="project-progress-and-correction", context=context[0],
                template_slot=f"{style}:{language}:{offset}",
                obsolete=(refs[0],) if category == "current" else (),
                wrong_person=(refs[10],) if 10 in forbidden else (),
            ))
    # Background chapters mimic revisitations and common vocabulary without
    # inventing extra labels. Gaps deliberately break weekly regularity.
    titles = ("Notebook", "Long day", "Unsorted", "After breakfast", "Loose pages", "Evening")
    person_dates = [rng.randrange(1_000) for _ in range(150)]
    person_count = max(2, min(150, size // 220))
    gap_pattern = (1, 1, 0, 0, 1, 3, 9, 24, 37)
    fillers = SPLIT_FILLERS.get(style, FILLERS)
    unrelated_facts = set()
    for index in range(len(entries.entries), size):
        person = index % person_count
        person_dates[person] += rng.choice(gap_pattern)
        day = (epoch + timedelta(days=person_dates[person] % 3_420)).isoformat()
        language = "hi" if rng.randrange(5) < 2 else "en"
        paragraphs = rng.choices((1, 3, 6, 12), weights=(35, 35, 25, 5))[0]
        passage = " ".join(rng.choices(fillers[language], k=paragraphs))
        if index % 13 == 0:
            locality = localities[index % len(localities)]
            project = projects[index % len(projects)]
            passage += f" {locality} {project} ke purane notes dekhe." if language == "hi" else (
                f" Looked through old {project} notes from {locality}."
            )
        supplied = ()
        if index % 83 == 0:
            locality = localities[index % len(localities)]
            project = projects[(index // 83) % len(projects)]
            entity = f"{project} {locality} public noticeboard"
            state = ("uncertain", "partial", "explicit")[index % 3]
            value = ("open the noticeboard", "share the new hours", "ask a volunteer")[index % 3]
            fact = Fact(entity, ("goal", "report")[index % 2], value, state, day)
            supplied = (fact,)
            unrelated_facts.add(fact)
            passage += (f" {entity} par {value} ka tentative note dekha." if language == "hi" else
                        f" On the {entity}, a volunteer left a tentative note to {value}.")
        entries.entries.append(Entry(f"bg-{seed}-{index}", day, rng.choice(titles), passage, language, facts=supplied))
    entries.facts = len({fact for entry in entries.entries for fact in entry.facts})
    entries.background_facts = len(unrelated_facts)
    return entries


def load_challenge(path: Path):
    source = json.loads(path.read_text(encoding="utf-8"))
    corpus = Corpus(origin="independently_authored")
    # Additional diagnostic types for existing authored question/distractor pairs.
    # Keep the original challenge passages, questions, groups and inputs intact.
    obsolete = {"hand4": ("c03",)}
    wrong_person = {
        "hand1": ("c02",), "hand2": ("c01",), "hand29": ("c28",), "hand30": ("c27",),
    }
    for passage in source["entries"]:
        labels = tuple(Fact(
            item["entity"], item["predicate"], item.get("value", ""), item.get("state", ""),
            item.get("from") or "", item.get("to") or "",
        ) for item in passage.get("facts", ()))
        corpus.entries.append(Entry(
            passage["id"], passage["date"], passage.get("title", ""), passage["text"],
            passage["language"], passage.get("visibility", "active"), labels,
        ))
    corpus.facts = len({fact for entry in corpus.entries for fact in entry.facts})
    corpus.aliases.update(source.get("aliases", {}))
    corpus.relationships.extend((edge["source"], edge["target"]) for edge in source.get("relationships", ()))
    for question in source["questions"]:
        expected = tuple(question["expected"])
        groups = tuple(tuple(group) for group in question.get("groups", ()))
        corpus.questions.append(Question(
            question["id"], question["language"], question["category"], question["text"],
            expected, groups or ((expected,) if expected else ()), tuple(question.get("forbidden", ())),
            question.get("as_of") or "", question.get("since") or "", question.get("until") or "",
            question.get("entity") or "", question.get("predicate") or "", question.get("answer") or "",
            obsolete=obsolete.get(question["id"], ()), wrong_person=wrong_person.get(question["id"], ()),
        ))
    validate(corpus)
    return corpus


def validate(corpus):
    visible = {entry.id: entry.visibility for entry in corpus.entries}
    if len(visible) != len(corpus.entries):
        raise ValueError("Duplicate evidence IDs")
    if len({question.id for question in corpus.questions}) != len(corpus.questions):
        raise ValueError("Duplicate question IDs")
    for question in corpus.questions:
        expected = set(question.expected)
        grouped = {ref for group in question.groups for ref in group}
        if expected != grouped or any(not group for group in question.groups):
            raise ValueError(f"Question {question.id} has inconsistent evidence groups")
        if any(visible.get(ref) != "active" for ref in expected):
            raise ValueError(f"Question {question.id} expects unavailable evidence")
        if set(question.forbidden) - visible.keys() or expected.intersection(question.forbidden):
            raise ValueError(f"Question {question.id} has invalid forbidden evidence")
        typed_distractors = set(question.obsolete).union(question.wrong_person)
        if typed_distractors.difference(question.forbidden) or set(question.obsolete).intersection(question.wrong_person):
            raise ValueError(f"Question {question.id} has inconsistent distractor types")
    if any(left not in visible or right not in visible for left, right in corpus.relationships):
        raise ValueError("Relationship points to unknown evidence")


def question_diversity(questions, origin):
    authored = origin == "independently_authored"
    return {
        "origin": origin,
        "question_instances": len(questions),
        "unique_question_ids": len({question.id for question in questions}),
        "distinct_exact_question_texts": len({question.text for question in questions}),
        "generated_scenario_instances": len({question.scenario for question in questions}) if not authored else None,
        "generated_story_families": sorted({question.story_family for question in questions}) if not authored else None,
        "generated_context_variations": sorted({question.context for question in questions}) if not authored else None,
        "generated_template_slots": len({question.template_slot for question in questions}) if not authored else None,
        "independently_authored_questions": len(questions) if authored else 0,
    }
