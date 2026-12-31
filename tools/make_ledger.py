#!/usr/bin/env python3
"""Adds to the build ledger from Claude Code session transcripts. The ledger only grows.

    python3 tools/make_ledger.py SESSIONS...

Each SESSIONS argument is a session file (`<session-id>.jsonl`) or a Claude Code project folder
(`~/.claude/projects/<project>/`), in which case every session in it is used. It writes

    docs/LEDGER.md             the front page: what this is, token usage, the list of parts
    docs/ledger/session-*.md   the conversations, split into parts a browser can show
    docs/ledger/TICKETS.md     an index by GitHub issue
    docs/ledger/USAGE.md       tokens per subagent, and totals per ticket, model and kind of work
    docs/ledger_sessions.json  what the script has to remember between runs

and reads two files kept by hand or by request: docs/ledger_notes.json (a sentence or two per ticket on
how it went) and docs/ledger_titles.json (titles of the issues, fetched with --refresh-titles).

What never changes once written: a prompt's number, the part it is in, and a part's name. So links into
the ledger keep working. New prompts go to the end of their session's last part, or into a new part
when the day changes or the part is full (see ledger_pages.PART_BYTES).

The ledger is additive. A session already in it is kept as it is when its transcript is no longer on
disk (Claude Code deletes old transcripts), or when the transcript now holds less than the ledger does.
A transcript that continues another one (a fork or a resume under a new id, which repeats the earlier
records) is part of the same session. A ledger that is still one single file is taken over as it is.

Options:
    --out DIR              write to DIR instead of docs/ (what DIR already holds is kept in the same way)
    --verify-against FILE  afterwards, check that every prompt of an old single-file ledger is still
                           there word for word; prints counts only
    --refresh-titles       fetch the issues' titles and states with `gh` first
    --scrub-file FILE      the list of words to remove, instead of .ledger-scrub at the repo root
    --check                write nothing; only scan the ledger that is there for private details

Usage is counted from the transcripts. If the `ccusage` tool is installed, its cost estimate is added
per session; the cost of one subagent is worked out from the price list below. Both are estimates at API
list prices, not a bill.

Email addresses, home paths, private network addresses and internal ids are scrubbed from everything
written. Extra words to remove (e.g. an employer's name) go one per line in `.ledger-scrub` at the repo
root (not committed), or comma-separated in the LEDGER_SCRUB environment variable. Before anything is
written all of it is scanned again, and the script stops if something private is left.
"""
import argparse, datetime, glob, hashlib, json, os, re, shutil, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ledger_pages as pages

REPO_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIELDS = ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens")

# US dollars per million tokens: input, 5-minute cache write, 1-hour cache write, cache read, output.
# From https://platform.claude.com/docs/en/about-claude/pricing
PRICES_READ_ON = "2026-12-30"
PRICES = {
    "claude-fable-5-2": (8, 10, 16, 0.20, 40),
    "claude-fable-5-1": (10, 12.5, 20, 0.25, 50),
    "claude-opus-5-6": (4, 5, 8, 0.20, 20),
    "claude-opus-5-5": (4, 5, 8, 0.20, 20),
    "claude-sonnet-5-6": (2, 2.5, 4, 0.10, 10),
    "claude-sonnet-5-5": (2, 2.5, 4, 0.10, 10),
    "claude-haiku-5-5": (0.10, 0.125, 0.20, 0.01, 0.50),
}
LONG_PROMPT = {"claude-haiku-5-5": (100_000, 5)}  # prompts over this many tokens cost this many times as much


# --- scrubbing ----------------------------------------------------------------------------------------

EMAIL = re.compile(r"[\w.+-]+@[\w-]+\.[\w.-]+")
HOME = re.compile(r"/home/(?!user\b)\w[\w.-]*")
PRIVATE_IP = re.compile(r"(?<![\d.])(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?!\.?\d)")


def word_pattern(word):
    """Finds a word to scrub where a word begins, also inside a joined name (`AcmeCorp`, `myAcme`), but
    not in the middle of another word: a name `Kate` is not removed from `skated`."""
    w = re.escape(word)
    camel = re.escape(word[:1].upper() + word[1:])
    return re.compile(r"(?<![^\W\d_])(?i:%s)|(?<=[a-z])%s" % (w, camel) if word[:1].isalpha() else "(?i)" + w)


class Scrubber:
    def __init__(self, words=(), home=None):
        self.home = home or os.path.expanduser("~")
        self.user = os.path.basename(self.home)
        self.words = [word_pattern(w.strip()) for w in words if w.strip()]

    def __call__(self, s):
        s = EMAIL.sub(lambda m: m.group(0) if m.group(0).startswith("noreply@") else "[email removed]", s)
        s = s.replace(self.home, "~").replace("-home-%s-" % self.user, "-home-user-")
        s = HOME.sub("~", s)
        s = PRIVATE_IP.sub("[address removed]", s)
        s = re.sub(r"toolu_\w+", "[id]", s)
        for word in self.words:
            s = word.sub("[employer]", s)
        return re.sub(r"/tmp/claude-\d+/s/\d+", "/tmp/claude-session", s)

    def leaks(self, name, text):
        """["file:line: what kind of thing"] for everything private in a text. Never the thing itself."""
        found = []
        for number, line in enumerate(text.split("\n"), 1):
            kinds = []
            if any(not m.group(0).startswith("noreply@") for m in EMAIL.finditer(line)):
                kinds.append("an email address")
            if HOME.search(line) or self.home + "/" in line:
                kinds.append("a home path")
            if PRIVATE_IP.search(line):
                kinds.append("a private network address")
            if any(w.search(line) for w in self.words):
                kinds.append("a word from the scrub list")
            found += ["%s:%d: %s" % (name, number, k) for k in kinds]
        return found


# --- reading transcripts ------------------------------------------------------------------------------

def records(path):
    """The records of a transcript. The last line of a conversation still going on may be cut off."""
    with open(path) as f:
        for line in f:
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if isinstance(d, dict):
                yield d


def sid_of(path):
    return os.path.basename(path)[:-len(".jsonl")]


def started(path):
    return next((d["timestamp"] for d in records(path) if d.get("timestamp")), "")


def parent(path):
    """Id of the session this transcript was forked or resumed from, or None. A transcript also
    names itself here once it has been compacted; that is not a parent."""
    found = None
    for d in records(path):
        if d.get("type") == "derived-from":
            for other in d.get("sessions", []):
                if other.get("id") != sid_of(path):
                    found = other.get("id")
    return found


def find_chains(paths):
    """[(key, [transcript, those that continue it...])] in the order the sessions started. The key comes
    from the first session's id, also when that transcript itself is gone and only its continuation is left."""
    paths = sorted(paths, key=started)
    parents = {sid_of(p): parent(p) for p in paths}
    chains = {}
    for path in paths:
        sid, seen = sid_of(path), set()
        while parents.get(sid) and sid not in seen:
            seen.add(sid)
            sid = parents[sid]
        chains.setdefault(sid, []).append(path)
    return [(digest(sid, 12), sorted(c, key=lambda p: sid_of(p) != sid)) for sid, c in chains.items()]


def digest(s, length):
    return hashlib.sha256(s.encode()).hexdigest()[:length]


def list_cost(model, u):
    """Estimated cost in US dollars of one request, or None for a model that is not in the price list."""
    if model not in PRICES:
        return None
    price = PRICES[model]
    once, write, read, out = (u.get(f) or 0 for f in FIELDS)
    hour = min((u.get("cache_creation") or {}).get("ephemeral_1h_input_tokens") or 0, write)
    cost = (once * price[0] + (write - hour) * price[1] + hour * price[2] + read * price[3] + out * price[4]) / 1e6
    limit, factor = LONG_PROMPT.get(model, (None, 1))
    if limit and once + write + read > limit:
        cost *= factor
    return cost * (2 if u.get("speed") == "fast" else 1)


def agent_files(chain):
    """{agent id: [its transcripts]}. A continued session carries copies of the earlier agents, and a copy
    can be longer than the original when the agent was resumed after the fork."""
    found = {}
    for session in chain:
        for f in sorted(glob.glob(session[:-len(".jsonl")] + "/subagents/agent-*.jsonl")):
            found.setdefault(os.path.basename(f)[len("agent-"):-len(".jsonl")], []).append(f)
    return found


def count_usage(chain):
    """{(agent id or None for the main conversation, model): [input, cache write, cache read, output, cost]}"""
    files = [(None, p) for p in chain] + [(a, p) for a, copies in agent_files(chain).items() for p in copies]
    seen = {}  # a streamed reply is logged several times, and again in a continued session: the last record wins
    for who, path in files:
        for d in records(path):
            m = d.get("message") if d.get("type") == "assistant" else None
            if isinstance(m, dict) and m.get("usage"):
                key = (m.get("id"), d.get("requestId"))
                seen[key] = (seen[key][0] if key in seen else who, m.get("model"), m["usage"])
    total = {}
    for who, model, u in seen.values():
        row = total.setdefault((who, model), [0, 0, 0, 0, 0.0])
        for i, f in enumerate(FIELDS):
            row[i] += u.get(f) or 0
        cost = list_cost(model, u)
        row[4] = None if cost is None or row[4] is None else row[4] + cost
    return {k: v for k, v in total.items() if any(v[:4])}


def ccusage_costs():
    """{session id: {model: cost in USD}} from ccusage, or {} if it is not installed."""
    if not shutil.which("ccusage"):
        return {}
    try:
        data = json.loads(subprocess.run(["ccusage", "session", "--json"], capture_output=True, text=True, timeout=120).stdout)
        return {s["period"]: {b["modelName"]: b["cost"] for b in s["modelBreakdowns"]} for s in data["session"]}
    except Exception:
        return {}


def usage_rows(chain, counted, costs, old):
    """[[model, used by, input, cache write, cache read, output, ccusage cost, list price cost], ...] for one
    session. A model's figures never go down: subagent transcripts are deleted too."""
    per_model = {}
    for (who, model), row in counted.items():
        entry = per_model.setdefault(model, {"where": set(), "row": [0, 0, 0, 0], "cost": 0.0})
        entry["where"].add("main" if who is None else "subagents")
        entry["row"] = [a + b for a, b in zip(entry["row"], row)]
        entry["cost"] = None if row[4] is None or entry["cost"] is None else entry["cost"] + row[4]
    before = {r[0]: list(r) + [None] * (8 - len(r)) for r in old}
    rows = dict(before)
    for model, entry in per_model.items():
        found = [costs[sid_of(p)][model] for p in chain if model in costs.get(sid_of(p), {})]
        was = before.get(model)
        if was and sum(was[2:6]) > sum(entry["row"]):
            continue
        cost = sum(found) if found else (was[6] if was else None)
        rows[model] = [model, " + ".join(sorted(entry["where"]))] + entry["row"] + [cost, entry["cost"]]
    return sorted(rows.values(), key=lambda r: -r[5])


TICKET_SH = re.compile(r"(?:^|[\n;&|({]|\bdo\b|\bthen\b)\s*(?:\w+=\S*\s+)*(?:timeout\s+\S+\s+)?(?:[^\s;&|]*/)?ticket\.sh\s+"
                       r"(start|pr|changes|merge|drop)\s+(?:\"?\$\{?(\w+)\}?\"?|(\d+))")


def ticket_commands(command):
    """[(verb, issue)] for the ticket.sh and `gh issue close` calls in a shell command."""
    command = re.sub(r"<<-?\s*['\"]?(\w+)['\"]?.*?\n\s*\1\b", "", command, flags=re.S)  # text fed to a program
    loops = {m.group(1): m.group(2).split() for m in re.finditer(r"\bfor\s+(\w+)\s+in\s+([\d ]+)", command)}
    found = []
    for m in TICKET_SH.finditer(command):
        found += [(m.group(1), int(n)) for n in ([m.group(3)] if m.group(3) else loops.get(m.group(2), []))]
    found += [("close", int(n)) for n in re.findall(r"\bgh issue close\s+(\d+)", command)]
    return found


NEW_MESSAGE = re.compile(r"The user sent a new message while you were working:\s*(.*?)\s*\n\s*This is how Claude Code surfaces", re.S)
AGENT_MESSAGE = re.compile(r'<agent-message from="(\w+)">\s*(.*?)\s*</agent-message>', re.S)


class Session:
    """What one conversation holds: its own transcript and those that continue it."""

    def __init__(self, chain, scrub):
        self.chain, self.scrub = chain, scrub
        self.blocks = [[]]  # what comes before the first prompt, then one list of text pieces per prompt
        self.days = []      # the day of each prompt
        self.events = []    # [prompt, what was done, issue]
        self.launches = {}  # tool use id of an Agent call: (prompt, input)
        self.messages = []  # (prompt, agent id) for each message sent to a subagent
        self.notices = {}   # agent id: [(time it came, seconds it ran), ...]
        self.stopped = set()
        self.tools = []
        self.reports = set()
        self.agents = {}
        for session in chain:
            for meta in glob.glob(session[:-len(".jsonl")] + "/subagents/*.meta.json"):
                with open(meta) as f:
                    self.agents[os.path.basename(meta)[len("agent-"):-len(".meta.json")]] = json.load(f)
        self.read()

    def add(self, text):
        self.flush()
        self.blocks[-1].append(text)

    def flush(self):
        if self.tools:
            tools, self.tools = self.tools, []
            self.add("<details><summary>%d tool call%s</summary>\n" % (len(tools), "s" if len(tools) > 1 else ""))
            self.blocks[-1] += ["- " + t for t in tools] + ["\n</details>\n"]

    def prompt(self, txt, when):
        txt = re.sub(r"<(system-reminder|ide_\w+)>.*?</\1>", "", txt, flags=re.S).strip()
        txt = re.sub(r"\[Image: source: [^\]]*\]", "[attached: a screenshot of the editor's file explorer]", txt)
        if not txt:
            return
        if txt.startswith("[attached:") and len(self.blocks) > 1 and len(self.blocks[-1]) == 1 and not self.tools:
            self.blocks[-1][0] += ">\n> " + txt + "\n"
            return
        self.flush()
        self.blocks.append(["\n".join("> " + x for x in self.scrub(txt).split("\n")) + "\n"])
        self.days.append((when or "")[:10])

    def report(self, agent, text):
        if (agent, text) in self.reports:
            return
        self.reports.add((agent, text))
        meta = self.agents.get(agent, {})
        self.add("<details><summary>Subagent report: %s (%s)</summary>\n\n" % (self.scrub(meta.get("description", "subagent")), meta.get("model", ""))
                 + fence(self.scrub(text)) + "\n\n</details>\n")

    def notice(self, text, when):
        for part in re.findall(r"<task-notification>(.*?)</task-notification>", text, re.S):
            agent = re.search(r"<task-id>(\w+)</task-id>", part)
            ran = re.search(r"<duration_ms>(\d+)</duration_ms>", part)
            if agent and ran:
                self.notices.setdefault(agent.group(1), []).append((seconds(when), int(ran.group(1)) / 1000))
            elif agent and "<status>killed" in part:
                self.stopped.add(agent.group(1))

    def read(self):
        done = set()  # a continued session repeats the earlier records under new ids
        creating = {}
        for session in self.chain:
            for d in records(session):
                t, when = d.get("type"), d.get("timestamp")
                if t in ("user", "assistant", "attachment", "system") and when:
                    key = (t, when, json.dumps(d.get("message") or d.get("attachment") or d.get("subtype"), sort_keys=True))
                    if key in done:
                        continue
                    done.add(key)
                if t == "system" and d.get("subtype") == "compact_boundary":
                    self.add("---\n\n*The conversation was compacted here: the assistant continued from a summary of everything above.*\n")
                elif t == "attachment":  # something that came in while the assistant was mid-task
                    self.attachment(d.get("attachment") or {}, when)
                elif t in ("user", "assistant") and not d.get("isCompactSummary"):
                    content = d["message"].get("content")
                    if isinstance(content, str):
                        self.text_message(content, when)
                    elif t == "user":
                        self.user_message(content or [], when, d.get("toolUseResult"), creating)
                    else:
                        self.reply(content or [], creating)
        self.flush()

    def attachment(self, att, when):
        if att.get("type") != "queued_command":
            return
        kind, text = (att.get("origin") or {}).get("kind"), att.get("prompt")
        if kind == "human":
            parts = [x.get("text", "") for x in text if isinstance(x, dict)] if isinstance(text, list) else [text or ""]
            self.prompt("\n\n".join(parts) + "\n\n(sent while the assistant was working)", when)
        elif isinstance(text, str):
            self.notice(text, when)
            for m in AGENT_MESSAGE.finditer(text) if kind == "peer" else ():
                self.report(m.group(1), m.group(2))

    def text_message(self, content, when):
        self.notice(content, when)
        m = AGENT_MESSAGE.search(content)
        if m:
            return self.report(m.group(1), m.group(2))
        m = NEW_MESSAGE.search(content)
        if m:
            self.prompt(m.group(1), when)

    def user_message(self, content, when, result, creating):
        text = "\n\n".join(b["text"] for b in content if b.get("type") == "text").strip()
        if text:  # one prompt per message, even when it carries several text parts
            m = NEW_MESSAGE.search(text)
            self.prompt(m.group(1) if m else text, when)
        for b in content:
            if b.get("type") == "tool_result":
                if b.get("tool_use_id") in creating:
                    made = re.findall(re.escape(pages.REPO) + r"/issues/(\d+)", json.dumps(b.get("content")))
                    self.events += [[creating[b["tool_use_id"]], "create", int(n)] for n in dict.fromkeys(made)]
                if isinstance(result, dict) and result.get("agentId") and result.get("totalDurationMs"):  # it was waited for
                    self.notices.setdefault(result["agentId"], []).append((seconds(when), result["totalDurationMs"] / 1000))

    def reply(self, content, creating):
        for b in content:
            if b.get("type") == "text" and b["text"].strip():
                self.add("**Claude:**\n\n" + self.scrub(b["text"].strip()) + "\n")
            elif b.get("type") == "tool_use":
                i, name, at = b["input"], b["name"], max(1, len(self.blocks) - 1)
                if name == "Agent":
                    self.launches[b["id"]] = (at, i)
                    self.add("<details><summary>Subagent brief: %s (%s)</summary>\n\n" % (self.scrub(i.get("description", "")), i.get("model") or i.get("subagent_type", "default"))
                             + fence(self.scrub(i.get("prompt", ""))) + "\n\n</details>\n")
                    continue
                if name == "SendMessage":
                    self.messages.append((at, i.get("to")))
                if name == "Bash":
                    command = i.get("command", "")
                    self.events += [[at, verb, issue] for verb, issue in ticket_commands(command)]
                    if "gh issue create" in command:
                        creating[b["id"]] = at
                what = i.get("description") or i.get("file_path") or i.get("query") or i.get("skill") or ""
                self.tools.append(self.scrub(("`%s` %s" % (name, what)).strip()))

    def texts(self):
        return ["\n".join(b).strip("\n") for b in self.blocks]

    def subagents(self, counted):
        """One record per subagent run. One that was sent another message later and went on is one run."""
        files, found = agent_files(self.chain), []
        calls = {a: set() for a in files}  # tool calls of each agent
        inner = {}                         # Agent calls made by subagents: id: (agent that made it, input)
        for a, copies in files.items():
            for path in copies:
                for d in records(path):
                    if d.get("type") == "assistant" and isinstance(d["message"].get("content"), list):
                        for b in d["message"]["content"]:
                            if b.get("type") == "tool_use":
                                calls[a].add(b["id"])
                                if b["name"] == "Agent":
                                    inner[b["id"]] = (a, b["input"])
        for a in files:
            meta, launch, by = self.agents.get(a, {}), None, a
            for _ in range(10):  # up to the call in the main conversation
                use = self.agents.get(by, {}).get("toolUseId")
                if use in self.launches or use not in inner:
                    launch = self.launches.get(use)
                    break
                by = inner[use][0]
            own = launch[1] if launch and by == a else inner.get(meta.get("toolUseId"), (None, {}))[1]
            rows = {m: r for (who, m), r in counted.items() if who == a}
            ran, runs = active_time(self.notices.get(a, []))
            found.append({
                "id": digest(a, 10), "prompt": launch[0] if launch else 1,
                "what": self.scrub(meta.get("description") or own.get("description") or "subagent"),
                "type": meta.get("agentType") or own.get("subagent_type") or "general-purpose",
                "usage": [[m] + r for m, r in sorted(rows.items(), key=lambda kv: -kv[1][3])],
                "tools": len(calls[a]), "seconds": ran, "runs": runs, "stopped": a in self.stopped,
                "ticket": pages.brief_ticket(meta.get("description", ""), own.get("prompt", ""))})
            if found[-1]["ticket"]:
                self.events += [[at, "tell", found[-1]["ticket"]] for at, to in self.messages if to == a]
        return sorted(found, key=lambda r: r["prompt"])


def fence(s):
    f = "````"
    while f in s:
        f += "`"
    return f + "text\n" + s.strip() + "\n" + f


def seconds(when):
    return datetime.datetime.fromisoformat(when.replace("Z", "+00:00")).timestamp() if when else 0


def active_time(notices):
    """(seconds, times started) from an agent's completion notices. An agent that waits for its own
    background work reports several times with a growing figure; only a stretch that began after the last
    report is a new start."""
    total, last, end, runs = 0, 0, None, 0
    for came, ran in sorted(set(notices)):
        if end is not None and came - ran < end - 5 and ran >= last:
            total += ran - last
        else:
            total, runs = total + ran, runs + 1
        last, end = ran, came
    return (round(total) if runs else None), runs


# --- the ledger ---------------------------------------------------------------------------------------

def merge_agents(old, new):
    """A subagent whose transcript is gone, or now holds less, stays as it was counted."""
    size = lambda r: sum(sum(u[1:5]) for u in r["usage"])
    kept = {r["id"]: r for r in old}
    for r in new:
        if r["id"] not in kept or size(r) >= size(kept[r["id"]]):
            kept[r["id"]] = r
    return sorted(kept.values(), key=lambda r: r["prompt"])


def update(paths, source, scrub, costs=None):
    """The ledger in folder `source`, brought up to date from the transcripts: the state to render."""
    costs = costs or {}
    state = pages.load(source)
    before = {s["key"]: s["prompts"] for s in state["sessions"]}
    held = {s["key"]: s for s in state["sessions"]}
    chains = find_chains(paths)
    for key, chain in chains:
        new, rec = Session(chain, scrub), held.get(key)
        texts = new.texts()
        prompts = len(texts) - 1
        if rec:
            size, was = sum(map(len, texts)), sum(map(len, rec["blocks"]))
            if prompts < rec["prompts"] or prompts == rec["prompts"] and size < was * 0.98:
                print("kept session of %s as it is: the ledger has %d prompts (%d characters), its transcript now %d (%d)"
                      % (rec["started"][:10], rec["prompts"], was, prompts, size), file=sys.stderr)
                continue
        else:
            rec = {"key": key, "numbers": [], "parts": [], "usage": [], "agents": [], "events": []}
            state["sessions"].append(rec)
        counted = count_usage(chain)
        agents = merge_agents(rec["agents"], new.subagents(counted))
        rec.update(started=rec.get("started") or started(chain[0]), prompts=prompts, blocks=texts, days=new.days,
                   usage=usage_rows(chain, counted, costs, rec["usage"]), agents=agents,
                   events=[list(e) for e in dict.fromkeys(tuple(e) for e in rec["events"] + new.events)])
    given = {key for key, _ in chains}
    for rec in state["sessions"]:
        if rec["key"] not in given:
            print("kept session of %s as it is: its transcript was not given" % rec["started"][:10], file=sys.stderr)
        if rec["prompts"] < before.get(rec["key"], 0):
            sys.exit("refusing to write: a session would shrink from %d prompts to %d" % (before[rec["key"]], rec["prompts"]))
    pages.arrange(state)
    if sum(s["prompts"] for s in state["sessions"]) < sum(before.values()):
        sys.exit("refusing to write: the ledger would shrink")
    return state


def write(files, out, scrub):
    """Writes {path: text} below `out`, unless something private is left in it."""
    leaks = [leak for name, text in sorted(files.items()) for leak in scrub.leaks(name, text)]
    if leaks:
        sys.exit("nothing written, private details left in:\n  " + "\n  ".join(leaks))
    for name, text in files.items():
        path = os.path.join(out, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path + ".new", "w") as f:
            f.write(text)
        os.replace(path + ".new", path)


def refresh_titles(path):
    found = json.loads(subprocess.run(["gh", "issue", "list", "--repo", pages.REPO, "--state", "all", "--limit", "1000", "--json", "number,title,state"],
                                      capture_output=True, text=True, check=True).stdout)
    with open(path, "w") as f:
        f.write(pages.dump({str(i["number"]): {"title": i["title"], "state": i["state"].lower()} for i in sorted(found, key=lambda i: i["number"])}))


def read_json(path):
    if not os.path.exists(path):
        return {}
    with open(path) as f:
        return json.load(f)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("sessions", nargs="*", metavar="SESSIONS")
    p.add_argument("--out", metavar="DIR")
    p.add_argument("--verify-against", metavar="FILE")
    p.add_argument("--refresh-titles", action="store_true")
    p.add_argument("--scrub-file", metavar="FILE")
    p.add_argument("--check", action="store_true")
    args = p.parse_args(argv)
    docs = os.path.join(REPO_DIR, "docs")
    out = args.out or docs
    words = os.environ.get("LEDGER_SCRUB", "").split(",")
    scrub_file = args.scrub_file or os.path.join(REPO_DIR, ".ledger-scrub")
    if os.path.exists(scrub_file):
        with open(scrub_file) as f:
            words += f.read().splitlines()
    elif args.scrub_file:
        sys.exit("no such file: " + scrub_file)
    else:
        print("warning: there is no .ledger-scrub here, so only the general patterns are scrubbed", file=sys.stderr)
    scrub = Scrubber(words)

    if args.check:
        found, leaks = [os.path.join(out, "LEDGER.md"), os.path.join(out, "ledger_sessions.json")] + sorted(glob.glob(os.path.join(out, "ledger", "*.md"))), []
        for path in found:
            with open(path) as f:
                leaks += scrub.leaks(os.path.relpath(path, out), f.read())
        sys.exit("private details in:\n  " + "\n  ".join(leaks) if leaks else print("%d files, nothing private found" % len(found)))
    if args.refresh_titles:
        refresh_titles(os.path.join(docs, "ledger_titles.json"))
    paths = []
    for a in args.sessions:
        paths += sorted(glob.glob(os.path.join(a, "*.jsonl"))) if os.path.isdir(a) else [a]
    if not paths:
        if args.refresh_titles:
            return
        p.error("give at least one session file or project folder")
    old = None
    if args.verify_against:  # read before writing: it may be the file about to be replaced
        with open(args.verify_against) as f:
            old = f.read()

    source = out if os.path.exists(os.path.join(out, "LEDGER.md")) else docs
    state = update(paths, source, scrub, ccusage_costs())
    files = pages.render(state, read_json(os.path.join(docs, "ledger_titles.json")), read_json(os.path.join(docs, "ledger_notes.json")), scrub, PRICES_READ_ON)
    broken = pages.broken_links(files)
    if broken:
        sys.exit("nothing written, links that lead nowhere:\n  " + "\n  ".join(broken))
    write(files, out, scrub)
    print("%d sessions, %d prompts, %d parts, %d subagents" % (len(state["sessions"]), sum(s["prompts"] for s in state["sessions"]),
                                                               sum(len(s["parts"]) for s in state["sessions"]), sum(len(s["agents"]) for s in state["sessions"])))
    if old is not None:
        checked, same, moved, whole = pages.verify(old, pages.load(out), scrub)
        print("verify: %d prompts in the old ledger; word for word in the new one: %d under the same number, %d under another; missing: %d. "
              "%d of them with every line that followed" % (checked, same, moved, checked - same - moved, whole))
        if same + moved < checked:
            sys.exit(1)


if __name__ == "__main__":
    main()
