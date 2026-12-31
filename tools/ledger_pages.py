"""The pages of the build ledger: how it is split into parts, read back, indexed and laid out.

Used by make_ledger.py, which says what the ledger is. Nothing here reads a transcript.
"""
import json, os, re, sys

REPO = "soniccyclone/neon-arena"
PART_BYTES = 250_000  # a new part begins when the next prompt would take the part over this
PAGE_BYTES = 300_000  # a part whose last prompt grew past this goes on in "-more" pages. GitHub renders up to about 500 KB
REOPENED = " (code block continued)"  # ends a line that is not part of the text: it opens a cut code block again
BEGIN, END = "<!-- ledger: session %s -->\n", "\n<!-- ledger: end -->"
SKILL_BYTES = 20_000  # a "prompt" longer than this is a file or skill that was loaded, not something a person typed


# --- state: what is kept between runs, and reading the ledger back ------------------------------------

def load(folder):
    """{"next": the next free prompt number, "sessions": [...]}, each session with its text in "blocks":
    what comes before its first prompt, then one text per prompt (without the heading)."""
    path, front = os.path.join(folder, "ledger_sessions.json"), os.path.join(folder, "LEDGER.md")
    if not os.path.exists(path):
        if os.path.exists(front):
            sys.exit("%s is missing: without it the ledger that is there would be lost" % path)
        return {"next": 1, "sessions": []}
    with open(path) as f:
        state = json.load(f)
    if isinstance(state, list):
        return take_over(state, front)
    for rec in state["sessions"]:
        rec["blocks"], numbers = [], prompt_numbers(rec)
        for i, part in enumerate(rec["parts"]):
            text = "\n".join(read_page(os.path.join(folder, "ledger", name), rec["key"]) for name in page_names(part))
            end = rec["parts"][i + 1]["first"] if i + 1 < len(rec["parts"]) else rec["prompts"] + 1
            blocks = split_blocks(text, numbers[part["first"] - 1:end - 1])
            rec["blocks"] += blocks if i == 0 else blocks[1:]
    return state


def read_page(path, key):
    with open(path) as f:
        text = f.read()
    text = text[text.index(BEGIN % key) + len(BEGIN % key):text.rindex(END)]
    return text.split("\n", 1)[1] if text.split("\n", 1)[0].endswith(REOPENED) else text


def take_over(old, front):
    """The state for a ledger that is still one single file."""
    with open(front) as f:
        text = f.read()
    state, number = {"next": 1, "sessions": []}, 0
    for rec in old:
        mark = "<!-- session %s -->" % rec["key"]
        if mark not in text:
            sys.exit("the old ledger does not hold the session that began on " + rec["started"][:10])
        at = text.index(mark) + len(mark)
        end = min([x for x in (text.find("\n## Session ", at), text.find("\n*The ledger ends here", at)) if x >= 0] or [len(text)])
        numbers = list(range(number + 1, number + rec["prompts"] + 1))
        number += rec["prompts"]
        state["sessions"].append({
            "key": rec["key"], "started": rec["started"], "prompts": rec["prompts"], "parts": [], "agents": [], "events": [],
            "numbers": [[numbers[0], numbers[-1]]] if numbers else [], "usage": rec["usage"],
            "blocks": split_blocks(text[at:end].strip("\n"), numbers)})
    state["next"] = number + 1
    return state


def split_blocks(text, numbers):
    """[text before the first prompt, text of each prompt] for the prompts with these numbers, in order."""
    text, blocks = "\n" + text + "\n", []
    for n in numbers:
        head = "\n---\n\n### Prompt %d\n" % n
        at = text.find(head)
        if at < 0:
            sys.exit("the ledger should hold prompt %d and does not" % n)
        blocks.append(text[:at].strip("\n"))
        text = text[at + len(head):]
    return blocks + [text.strip("\n")]


def prompt_numbers(rec):
    return [n for first, last in rec["numbers"] for n in range(first, last + 1)]


def page_names(part):
    return [part["file"] + ".md"] + [part["file"] + "-more-%d.md" % i for i in range(1, part.get("pages", 1))]


def arrange(state):
    """Gives new sessions and prompts their number and part. What has one keeps it."""
    state["sessions"].sort(key=lambda s: s["started"])
    for rec in sorted(state["sessions"], key=lambda s: (s.get("n") or 1e9, s["started"])):
        rec["n"] = rec.get("n") or 1 + max([s.get("n") or 0 for s in state["sessions"]])
    state["sessions"].sort(key=lambda s: s["n"])
    for rec in state["sessions"]:
        for _ in range(rec["prompts"] - len(prompt_numbers(rec))):
            if rec["numbers"] and rec["numbers"][-1][1] == state["next"] - 1:
                rec["numbers"][-1][1] += 1
            else:
                rec["numbers"].append([state["next"], state["next"]])
            state["next"] += 1
        size = lambda i: len(rec["blocks"][i].encode()) + 40
        placed = rec.get("placed", 0)
        parts = rec["parts"]
        full = sum(size(i) for i in range(parts[-1]["first"], placed + 1)) if parts else 0
        for i in range(placed + 1, rec["prompts"] + 1):
            day = (rec["days"][i - 1] if i <= len(rec.get("days", [])) else "") or (parts[-1]["day"] if parts else rec["started"][:10])
            if not parts or parts[-1]["day"] != day or full + size(i) > PART_BYTES:
                same = sum(p["day"] == day for p in parts)
                parts.append({"file": "session-%d-%s%s" % (rec["n"], day, "-%d" % (same + 1) if same else ""), "day": day, "first": i})
                full = 0
            full += size(i)
        rec["placed"] = rec["prompts"]


def dump(value):
    """JSON with one line per item, so that a run changes few lines."""
    flat = lambda v: json.dumps(v, ensure_ascii=False)
    if isinstance(value, dict) and "sessions" not in value:
        return "{\n" + ",\n".join(" %s: %s" % (flat(k), flat(v)) for k, v in value.items()) + "\n}\n"
    sessions = []
    for rec in value["sessions"]:
        lines = []
        for k, v in rec.items():
            if k in ("blocks", "days"):
                continue
            many = isinstance(v, list) and k != "numbers" and v
            lines.append('   %s: %s' % (flat(k), "[\n" + ",\n".join("    " + flat(x) for x in v) + "\n   ]" if many else flat(v)))
        sessions.append("  {\n" + ",\n".join(lines) + "\n  }")
    return '{\n "next": %d,\n "sessions": [\n%s\n ]\n}\n' % (value["next"], ",\n".join(sessions))


# --- finding tickets ----------------------------------------------------------------------------------

def brief_ticket(description, brief):
    """The issue a subagent worked on: named in its short description, or else the first one its brief names."""
    for text, pattern in ((description, r"#(\d+)|\b(?:ticket|issue)\s+(\d+)"), (brief, r"\b(?:ticket|issue|issue view)\s+#?(\d+)|(?<!\w)#(\d+)\b")):
        m = re.search(pattern, text, re.I)
        if m:
            return int(m.group(1) or m.group(2))
    return None


NAMED = re.compile(r"(?<![\w&/])#(\d{1,4})\b")
SPOKEN = re.compile(r"\b(?:tickets?|issues?|number|approved?|close|merge|start|finish|begin|work on|pound out|slam out|after)\s+#?(\d{1,4})\b(?!\s*(?:%|fps|ms|s\b|m\b|x\b))", re.I)
OTHER_REPO = re.compile(r"\b(?:Blender|PRs?|pull requests?)\s+(?:repo\s+)?#\d+", re.I)
ANSWER = re.compile(r"\W*(?:yes|yeah|yep|no|nah|ok|okay|sure|do|go|make|keep|approved?|like|let'?s|perfect|cut|drop|restore|i like|i approve)\b", re.I)


def owner_text(block):
    """What the owner typed, from a prompt's block."""
    lines = []
    for line in block.split("\n"):
        if not line.startswith(">"):
            break
        lines.append(line[2:])
    text = "\n".join(lines)
    return "" if len(text.encode()) > SKILL_BYTES else text


def reply_texts(block):
    """The assistant's own words after a prompt, one text per reply, without collapsed sections."""
    block = re.sub(r"<details>.*?\n</details>", "", block, flags=re.S)
    return block.split("**Claude:**\n")[1:]


def label(text, asked):
    if asked:
        return "answered a question about it"
    for name, pattern in (("approved, merged or closed it", r"\bapprov|\bmerge|\bclose\b|\bship it|\bfeels? (?:good|right)"),
                          ("started it", r"\bstart|\bbegin|\bnext up|\bpick ?up|\bwork on|\bpound out|\bslam out|\bget back to"),
                          ("wrote it up", r"\bwrite up|\bopen (?:a|the|another)|\bnew ticket|\blog a ticket")):
        if re.search(pattern, text, re.I):
            return name
    return "named it"


def index_tickets(state, titles, notes):
    """{issue: {"owner": [(prompt number, label)], "events": ..., "mentions": [...], "agents": [...]}}"""
    tickets, known = {}, {int(n) for n in titles}
    by_hand = notes.get("subagents", {})
    entry = lambda n: tickets.setdefault(n, {"owner": {}, "events": {}, "mentions": [], "agents": []})
    for rec in state["sessions"]:
        numbers = prompt_numbers(rec)
        known |= {issue for _, _, issue in rec["events"]}
        created, started, told = {}, {}, {}  # prompt: issues
        for prompt, verb, issue in rec["events"]:
            if verb == "tell":
                told.setdefault(prompt, []).append(issue)
                continue
            entry(issue)["events"].setdefault(verb, []).append(numbers[prompt - 1])
            if verb == "create":
                created.setdefault(prompt, []).append(issue)
        for agent in rec["agents"]:
            agent["for"] = by_hand.get(agent["what"], agent["ticket"])
            if agent["for"]:
                if not entry(agent["for"])["agents"]:
                    started.setdefault(agent["prompt"], []).append(agent["for"])
                entry(agent["for"])["agents"].append((rec, agent))
        last_reply = ""
        for i, block in enumerate(rec["blocks"][1:], 1):
            number, text, replies = numbers[i - 1], owner_text(block), reply_texts(block)
            clean = OTHER_REPO.sub("", text)
            for issue in created.get(i, []):
                entry(issue)["owner"][number] = "had it written up"
            for issue in started.get(i, []):
                entry(issue)["owner"].setdefault(number, "work on it began")
            for m in list(NAMED.finditer(clean)) + list(SPOKEN.finditer(clean)):
                if int(m.group(1)) in known:
                    entry(int(m.group(1)))["owner"].setdefault(number, label(clean, False))
            for issue in told.get(i, []):
                entry(issue)["owner"].setdefault(number, "passed on to its subagent")
            questions = [q for q in last_reply.strip().split("\n\n")[-3:] if "?" in q]
            if questions and (len(text) < 60 or ANSWER.match(text)):
                asked = {int(n) for n in NAMED.findall(OTHER_REPO.sub("", questions[-1]))} & known
                for issue in asked if len(asked) <= 2 else ():
                    entry(issue)["owner"].setdefault(number, label(text, True))
            for issue in {int(n) for r in replies for n in NAMED.findall(OTHER_REPO.sub("", r))} & known:
                if number not in entry(issue)["owner"]:
                    entry(issue)["mentions"].append(number)
            last_reply = replies[-1] if replies else ""
    return dict(sorted(tickets.items()))


KINDS = (("Reading web pages", r"^fetch\b"), ("Research and planning", r"^(?:research|plan)\b"),
         ("Performance", r"\bperf|tick cost|\bprofile|GDExtension"), ("Multiplayer", r"\bLAN\b|multiplayer"),
         ("Bots", r"\bbots?\b"), ("Sound", r"\bsounds?\b"),
         ("Tools, tests and docs", r"harness|sandbox|\btests?\b|ledger|web build"),
         ("Models, animation and maps", r"model|avatar|\bmaps?\b|\barms\b|renderer|\bpads\b|collider|swing|cut-out|arena"))


def kind_of(agent):
    if agent["type"] in ("Plan", "Explore"):
        return "Research and planning"
    return next((name for name, pattern in KINDS if re.search(pattern, agent["what"], re.I)), "Gameplay, controls and menus")


# --- laying out ---------------------------------------------------------------------------------------

def plain(s):
    """Text for a table cell or a list item: one line, nothing that markdown or HTML would act on."""
    return re.sub(r"([\\`*_\[\]<>|~])", r"\\\1", " ".join(s.split()))


def first_words(text, length=110):
    text = " ".join(re.sub(r"\(sent while the assistant was working\)", "", text).split())
    if len(text) > length:
        text = text[:length].rsplit(" ", 1)[0] + " …"
    return plain(text)


def money(v):
    return "n/a" if v is None else "$%.2f" % v


def total(values):
    values = [v for v in values if v is not None]
    return sum(values) if values else None


def number(v):
    return "{:,}".format(v)


def duration(s):
    if s is None:
        return "–"
    m = round(s / 60)
    return "%d h %02d min" % divmod(m, 60) if m >= 60 else "%d min" % m if m else "under 1 min"


def short(model):
    return model.replace("claude-", "")


def table(head, rows, align):
    line = lambda cells: "| " + " | ".join(str(c) for c in cells) + " |"
    return [line(head), "|" + "|".join({"l": "---", "r": "---:"}[a] for a in align) + "|"] + [line(r) for r in rows] + [""]


def tokens(agents):
    return [sum(u[i] for a in agents for u in a["usage"]) for i in range(1, 5)]


def cost(agents):
    return total(u[5] for a in agents for u in a["usage"])


def cut_pages(text):
    """Cuts a part's text into pages, between two lines that are outside code blocks and collapsed sections.
    Only a code block in a prompt may be cut when it is too long for a page: it ends with the quote it is in,
    and the next page opens it again."""
    out, page, size, safe = [], [], 0, None
    fence, depth, opened = None, 0, ""
    for line in text.split("\n"):
        page.append(line)
        size += len(line.encode()) + 1
        bare = re.sub(r"^(?:> ?)+", "", line)
        m = re.match(r"\s*(`{3,}|~{3,})(.*)", bare)
        if fence:
            if m and m.group(1).startswith(fence) and not m.group(2).strip():
                fence = None
        elif m:
            fence, opened = m.group(1), line
        else:
            depth = max(0, depth + line.startswith("<details>") - line.startswith("</details>"))
        if not fence and not depth and not bare.strip() and size <= PAGE_BYTES:
            safe = len(page)
        if size > PAGE_BYTES and not safe and fence and opened.startswith(">") and line.startswith(">"):
            out.append("\n".join(page))
            page, size = [opened + REOPENED], len(opened)
        elif size > PAGE_BYTES and safe:
            out.append("\n".join(page[:safe]))
            page, safe = page[safe:], None
            size = sum(len(x.encode()) + 1 for x in page)
    return out + ["\n".join(page)]


def links(numbers):
    return ", ".join("[%d](%s)" % n for n in numbers)


def render(state, titles, notes, scrub, prices_from):
    """{file name: text} for the whole ledger."""
    files, where = {}, {}  # where: prompt number: its page
    order = []
    for rec in state["sessions"]:
        numbers = prompt_numbers(rec)
        for i, part in enumerate(rec["parts"]):
            end = rec["parts"][i + 1]["first"] if i + 1 < len(rec["parts"]) else rec["prompts"] + 1
            text = [rec["blocks"][0]] if i == 0 and rec["blocks"][0] else []
            text += ["---\n\n### Prompt %d\n\n%s" % (numbers[p - 1], rec["blocks"][p]) for p in range(part["first"], end)]
            cut = cut_pages(scrub("\n\n".join(text)))
            part["pages"] = max(len(cut), part.get("pages", 1))
            cut += [""] * (part["pages"] - len(cut))
            part["range"], last = ranges(numbers[part["first"] - 1:end - 1]), None
            for name, body in zip(page_names(part), cut):
                for n in re.findall(r"(?m)^---\n\n### Prompt (\d+)$", body):
                    where.setdefault(int(n), name)
                    last = int(n)
                order.append((rec, part, name, body, last))
    for i, (rec, part, name, body, last) in enumerate(order):
        go = ["[← previous](%s)" % order[i - 1][2]] if i else []
        go += ["[Build ledger](../LEDGER.md)", "[Tickets](TICKETS.md)", "[Usage](USAGE.md)"]
        go += ["[next →](%s)" % order[i + 1][2]] if i + 1 < len(order) else []
        nav = " · ".join(go)
        more = name != part["file"] + ".md"
        head = "# Session %d · %s · prompts %s%s\n\n%s\n\n" % (rec["n"], part["day"], part["range"], " (continued)" if more else "", nav)
        if more:
            head += "*This page goes on with prompt %d, which began [here](%s#prompt-%d).*\n\n" % (last, where[last], last)
        files["ledger/" + name] = head + BEGIN % rec["key"] + body + END + "\n\n" + nav + "\n"
    link = lambda n: (n, "%s#prompt-%d" % (where[n], n))
    tickets = index_tickets(state, titles, notes)
    texts = {n: owner_text(b) for rec in state["sessions"] for n, b in zip(prompt_numbers(rec), rec["blocks"][1:])}
    files["ledger/TICKETS.md"] = tickets_page(tickets, titles, notes, texts, link)
    files["ledger/USAGE.md"] = usage_page(state, titles, link, prices_from)
    files["LEDGER.md"] = front_page(state, tickets, texts, link)
    files = {name: text if name.startswith("ledger/session-") else scrub(text) for name, text in files.items()}
    kept = [{k: v for k, v in rec.items() if k not in ("blocks", "days")} for rec in state["sessions"]]
    for rec in kept:
        rec["parts"] = [{k: v for k, v in part.items() if k != "range"} for part in rec["parts"]]
        rec["agents"] = [{k: v for k, v in a.items() if k != "for"} for a in rec["agents"]]
    files["ledger_sessions.json"] = scrub(dump({"next": state["next"], "sessions": kept}))
    return files


def ranges(numbers):
    out = []
    for n in numbers:
        if out and out[-1][1] == n - 1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return ", ".join("%d" % a if a == b else "%d–%d" % (a, b) for a, b in out)


def front_page(state, tickets, texts, link):
    sessions = state["sessions"]
    agents = [a for rec in sessions for a in rec["agents"]]
    out = ["# Build ledger", "",
           "Every conversation that produced this game, exported from the Claude Code session transcripts. It starts",
           "with setting up the Blender MCP server and modelling the lighthouse and avatars (kept in a separate repo),",
           "then covers building the game itself.", "",
           "**%d prompts** in %d sessions, %d subagents, %d tickets. Three ways in:" % (sum(s["prompts"] for s in sessions), len(sessions), len(agents), len(tickets)), "",
           "- **[By ticket](ledger/TICKETS.md):** every GitHub issue with the prompts that started, corrected and approved it, the subagents that built it and what they cost.",
           "- **[By subagent](ledger/USAGE.md):** tokens, cost and time of every subagent, and totals per ticket, model and kind of work.",
           "- **In order:** [the parts](#the-parts), below.", "",
           "## How to read it", "",
           "- **Prompts** are the human's messages, verbatim. A prompt keeps its number and its place, so a link to it keeps working.",
           "- **Claude** entries are the assistant's replies, verbatim.",
           "- Tool calls are reduced to one line each; their output is omitted.",
           "- Briefs given to subagents and the reports they sent back are in collapsed sections.",
           "- Email addresses, home paths, network addresses and internal ids have been scrubbed. Model reasoning is not included.",
           "- Numbers are given out as prompts enter the ledger. When a session went on after a later one had begun, its numbers continue after that one's.", "",
           "## Token usage", "",
           "Counted from the session transcripts when each session was last written. \"Cache write\" and \"cache",
           "read\" are input tokens stored in and served from the prompt cache; most input is cache reads,",
           "because each step re-reads the conversation so far. The requests that summarise a long conversation",
           "are not in the transcripts' usage records and are not counted."]
    rows = [(rec["n"], r) for rec in sessions for r in rec["usage"]]
    out += ["Cost is the `ccusage` tool's estimate at API list prices, not an amount billed.", ""] if any(r[6] is not None for _, r in rows) else [""]
    cells = [[n, r[0], r[1]] + [number(v) for v in r[2:6]] + [money(r[6])] for n, r in rows]
    cells.append(["**All**", "", ""] + ["**%s**" % number(sum(r[i] for _, r in rows)) for i in range(2, 6)] + ["**%s**" % money(total(r[6] for _, r in rows))])
    out += table(["Session", "Model", "Used by", "Input", "Cache write", "Cache read", "Output", "Est. cost"], cells, "lllrrrrr")
    out += ["## The parts", "", "Days are in UTC. The tickets listed are the ones the prompts of a part name, or that were worked on in it.", ""]
    for rec in sessions:
        numbers = prompt_numbers(rec)
        out += ["### Session %d" % rec["n"], "", "Began on %s, %d prompts." % (rec["started"][:10], rec["prompts"]), ""]
        rows = []
        for i, part in enumerate(rec["parts"]):
            end = rec["parts"][i + 1]["first"] if i + 1 < len(rec["parts"]) else rec["prompts"] + 1
            inside = numbers[part["first"] - 1:end - 1]
            touched = [n for n, t in tickets.items() if set(inside) & set(t["owner"]) or any(set(inside) & set(v) for v in t["events"].values())
                       or any(r is rec and part["first"] <= a["prompt"] < end for r, a in t["agents"])]
            nth = part["file"].split(part["day"])[1].strip("-")
            pages = page_names(part)
            name = "[%s%s](ledger/%s)" % (part["day"], ", part " + nth if nth else "", pages[0])
            name += "".join(", [page %d](ledger/%s)" % (k, p) for k, p in enumerate(pages[1:], 2))
            opening = next((texts[n] for least in (60, 25) for n in inside if len(texts[n]) >= least), "")
            rows.append([name, part["range"], ", ".join("[%d](ledger/TICKETS.md#ticket-%d)" % (n, n) for n in touched) or "–", "“%s”" % first_words(opening, 90) if opening else "a file or skill that was loaded, not something the owner typed"])
        out += table(["Part", "Prompts", "Tickets", "One of its first prompts"], rows, "llll")
    return "\n".join(out)


VERBS = (("create", "written up"), ("start", "work started"), ("pr", "pull request"), ("changes", "changes asked for"),
         ("merge", "merge run"), ("drop", "dropped"), ("close", "closed by hand"))


def tickets_page(tickets, titles, notes, texts, link):
    title = lambda n: titles.get(str(n), {}).get("title", "(title not fetched yet)")
    out = ["# Tickets", "", "[Build ledger](../LEDGER.md) · [Usage](USAGE.md)", "",
           "Every GitHub issue this ledger touches, in order of number. [What they cost](#by-cost) is at the end.", "",
           "**How this page is made.** `tools/make_ledger.py` builds it from the conversations; only the line in *italics* is written by hand",
           "(`docs/ledger_notes.json`). A prompt is listed under a ticket when it names the number, when the issue was created while it was being",
           "answered, when its first subagent was launched or a later one was sent a message under it, or when it answers a question that named the",
           "ticket. Labels such as \"started it\" and \"approved, merged or closed it\" are guessed from its words. So a prompt that says \"the sniper\" and no number is missed, one that names several tickets is listed under each, and a",
           "number that meant something else can slip in. \"Also mentioned\" are prompts whose replies name the ticket. Costs are those of the subagents",
           "briefed for the ticket, estimated at API list prices; work done in the main conversation is not split by ticket.", ""]
    spent = []
    for n, t in tickets.items():
        info, agents = titles.get(str(n), {}), [a for _, a in t["agents"]]
        out += ["## Ticket %d" % n, "", "**%s** · %s[issue on GitHub](https://github.com/%s/issues/%d)" % (plain(title(n)), info["state"] + " · " if info.get("state") else "", REPO, n), ""]
        note = notes.get("tickets", {}).get(str(n))
        if note:
            out += ["*%s*" % plain(note), ""]
        if t["owner"]:
            out += ["The owner's prompts:", ""] + ["- [Prompt %d](%s) · %s: “%s”" % (*link(p), what, first_words(texts[p])) for p, what in sorted(t["owner"].items())] + [""]
        steps = ["%s %s" % (name, links(link(p) for p in dict.fromkeys(t["events"][verb]))) for verb, name in VERBS if t["events"].get(verb)]
        if steps:
            out += ["Steps, by prompt: " + " · ".join(steps) + ".", ""]
        if t["mentions"]:
            out += ["Also mentioned: " + links(link(p) for p in t["mentions"]) + ".", ""]
        if agents:
            rows = [[plain(a["what"]), models(a), number(tokens([a])[3]), number(sum(tokens([a]))), money(cost([a])), duration(a["seconds"])] for a in agents]
            if len(agents) > 1:
                rows.append(["**Together**", "", "**%s**" % number(tokens(agents)[3]), "**%s**" % number(sum(tokens(agents))), "**%s**" % money(cost(agents)),
                             "**%s**" % duration(total(a["seconds"] for a in agents))])
            out += table(["Subagent", "Model", "Output tokens", "All tokens", "Est. cost", "Time"], rows, "llrrrr")
            spent.append((cost(agents) or 0, n, agents))
    out += ["## By cost", "", "Subagents only, dearest first.", ""]
    out += table(["Ticket", "Title", "Subagents", "All tokens", "Est. cost"],
                 [["[%d](#ticket-%d)" % (n, n), plain(title(n)), len(a), number(sum(tokens(a))), money(c)] for c, n, a in sorted(spent, key=lambda s: (-s[0], s[1]))], "llrrr")
    return "\n".join(out)


def models(agent):
    return ", ".join(short(u[0]) for u in agent["usage"]) or "–"


def usage_page(state, titles, link, prices_from):
    runs = [(rec, a) for rec in state["sessions"] for a in rec["agents"]]
    agents = [a for _, a in runs]
    everything = [r for rec in state["sessions"] for r in rec["usage"] if r[6] is not None and len(r) > 7 and r[7] is not None]
    tool, ours = sum(r[6] for r in everything), sum(r[7] for r in everything)
    out = ["# Usage by subagent", "", "[Build ledger](../LEDGER.md) · [Tickets](TICKETS.md)", "",
           "What delegating cost. Tokens are counted from each subagent's own transcript. Tokens per session, with the main conversation, are on the",
           "[front page](../LEDGER.md#token-usage).", "",
           "**Cost is an estimate at API list prices, not a bill.** It is worked out request by request from the",
           "[price list](https://platform.claude.com/docs/en/about-claude/pricing) as read on %s." % prices_from]
    if tool:
        out += ["As a check, the same sum over all sessions, main conversations included, gives %s; the `ccusage` tool gives %s, a difference of %.1f %%." % (money(ours), money(tool), 100 * abs(ours - tool) / tool)]
    grouped = lambda key: sorted(((k, [a for a in agents if key(a) == k]) for k in {key(a) for a in agents}), key=lambda g: (-(cost(g[1]) or 0), str(g[0])))
    row = lambda name, g: [name, len(g)] + [number(v) for v in tokens(g)] + [money(cost(g)), number(sum(a["tools"] for a in g)), duration(total(a["seconds"] for a in g))]
    head = ["Subagents", "Input", "Cache write", "Cache read", "Output", "Est. cost", "Tool calls", "Time"]
    bold = lambda cells: ["**%s**" % c if c != "" else "" for c in cells]
    everyone = bold(row("All", agents))
    out += ["", "## By model", ""] + table(["Model"] + head, [row(k, g) for k, g in grouped(models)] + [everyone], "lrrrrrrrr")
    out += ["## By kind of work", "", "The kind is guessed from the subagent's type and words in its short description (`KINDS` in `tools/ledger_pages.py`).", ""]
    out += table(["Kind of work"] + head, [row(k, g) for k, g in grouped(kind_of)] + [everyone], "lrrrrrrrr")
    out += ["## By ticket", "", "A subagent belongs to the ticket named in its description, or else to the first one named in its brief.", ""]
    name = lambda n: "[%d](TICKETS.md#ticket-%d) %s" % (n, n, plain(titles.get(str(n), {}).get("title", ""))) if n else "no ticket"
    out += table(["Ticket"] + head, [row(name(k), g) for k, g in grouped(lambda a: a["for"])] + [everyone], "lrrrrrrrr")
    out += ["## Every subagent", "",
            "In the order they were launched. The number links to the prompt they were launched under. Time is what the completion notices say, waiting for",
            "tests included; \"–\" means there was no notice. A subagent that was sent another message after it had finished, and went on, is one row",
            "with a note.", ""]
    rows = []
    for rec, a in runs:
        n, page = link(prompt_numbers(rec)[a["prompt"] - 1])
        remarks = (["resumed %s" % ("once" if a["runs"] == 2 else "%d times" % (a["runs"] - 1))] if a["runs"] > 1 else []) + (["stopped once" if a["runs"] else "stopped"] if a["stopped"] else [])
        rows.append(["[%d](%s)" % (n, page), plain(a["what"]) + (" (%s)" % ", ".join(remarks) if remarks else ""), a["type"], models(a),
                     "[%d](TICKETS.md#ticket-%d)" % (a["for"], a["for"]) if a["for"] else "–"]
                    + [number(v) for v in tokens([a])] + [money(cost([a])), a["tools"], duration(a["seconds"])])
    everyone[1:2] = ["", "", "", ""]
    out += table(["Prompt", "Subagent", "Type", "Model", "Ticket"] + head[1:], rows + [everyone], "lllllrrrrrrr")
    return "\n".join(out)


# --- checks -------------------------------------------------------------------------------------------

def anchors(text):
    """The anchors GitHub gives a page's headings."""
    found, fence = set(), None
    for line in text.split("\n"):
        m = re.match(r"(`{3,})", line)
        if m and not fence:
            fence = m.group(1)
        elif m and line.strip() == fence:
            fence = None
        elif not fence and re.match(r"#{1,6} ", line):
            slug = re.sub(r"[^\w\- ]", "", line.lstrip("#").strip().lower()).replace(" ", "-")
            found.add(slug)
    return found


def broken_links(files):
    """Links in what the script itself wrote (not in the conversations) that lead to no file or heading."""
    broken, known = [], {name: anchors(text) for name, text in files.items() if name.endswith(".md")}
    for name in known:
        text = files[name]
        if END in text:
            text = text[:text.index("<!-- ledger: session")] + text[text.rindex(END):]
        for target in re.findall(r"(?<!\\)\]\(([^)\s]+)\)", text):
            if target.startswith("https://"):
                continue
            path, _, anchor = target.partition("#")
            path = os.path.normpath(os.path.join(os.path.dirname(name), path)) if path else name
            if path not in known or anchor and anchor not in known[path]:
                broken.append("%s: %s" % (name, target))
    return sorted(set(broken))


def verify(old, state, scrub):
    """(prompts in an old single-file ledger, how many of them are in the new one word for word under the
    same number, how many under another number, how many still have everything that followed them). The old
    script gave a later session's prompts new numbers whenever an earlier session went on."""
    new = {n: b for rec in state["sessions"] for n, b in zip(prompt_numbers(rec), rec["blocks"][1:])}
    heads = list(re.finditer(r"(?m)^---\n\n### Prompt (\d+)\n\n", old))
    quoted = lambda block: "\n".join(line for line in block.split("\n\n")[0].split("\n") if line.startswith(">"))
    others = {}
    for n, block in new.items():
        others.setdefault(quoted(block), []).append(n)
    same = moved = whole = 0
    for m, following in zip(heads, heads[1:] + [None]):
        block = old[m.end():following.start() if following else len(old)]
        block = scrub(re.split(r"\n## Session \d|\n\*The ledger ends here", block)[0].strip("\n"))
        words, n = quoted(block), int(m.group(1))
        if not words or words not in others:
            continue
        if n in others[words]:
            same += 1
        else:
            moved += 1
            n = others[words].pop(0) if len(others[words]) > 1 else others[words][0]
        lines = iter(new[n].split("\n"))
        whole += all(any(line == other for other in lines) for line in block.split("\n"))
    return len(heads), same, moved, whole
