#!/usr/bin/env python3
"""Adds to docs/LEDGER.md from Claude Code session transcripts. The ledger only grows.

    python3 tools/make_ledger.py SESSIONS... [-o docs/LEDGER.md]

Each SESSIONS argument is a session file (`<session-id>.jsonl`) or a Claude Code project folder
(`~/.claude/projects/<project>/`), in which case every session in it is used. Sessions are written
in the order they started. Subagent metadata is read from the folder named after each session.

The ledger is additive. Each session's section is marked with a key, and its token figures are kept
in docs/ledger_sessions.json. A session already in the ledger is kept as it is when its transcript
is no longer on disk (Claude Code deletes old transcripts), or when the transcript now holds fewer
prompts than the ledger does. A session whose transcript is there is written again from it, which
only adds to it while that conversation goes on. A transcript that continues another one (a fork or
a resume under a new id, which repeats the earlier records) is part of the same session.

The ledger opens with a token usage table: tokens per model for each session, counted from the
transcripts (main conversation plus its subagents). If the `ccusage` tool is installed, its cost
estimate is added; that is an estimate at API list prices, not a bill.

Email addresses, the home path and internal ids are scrubbed. Extra words to remove (e.g. an
employer's name) go one per line in `.ledger-scrub` at the repo root (not committed), or
comma-separated in the LEDGER_SCRUB environment variable.
"""
import glob, hashlib, json, os, re, shutil, subprocess, sys

repo = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
args = sys.argv[1:]
out_path = os.path.join(repo, "docs/LEDGER.md")
if "-o" in args:
    out_path = args[args.index("-o") + 1]
    del args[args.index("-o"):args.index("-o") + 2]
sessions = []
for a in args:
    sessions += sorted(glob.glob(os.path.join(a, "*.jsonl"))) if os.path.isdir(a) else [a]
if not sessions:
    sys.exit(__doc__)
home = os.path.expanduser("~")
user = os.path.basename(home)
extra = os.environ.get("LEDGER_SCRUB", "").split(",")
if os.path.exists(os.path.join(repo, ".ledger-scrub")):
    extra += open(os.path.join(repo, ".ledger-scrub")).read().splitlines()
extra = [w.strip() for w in extra if w.strip()]


def started(path):
    for line in open(path):
        ts = json.loads(line).get("timestamp")
        if ts:
            return ts
    return ""


def parent(path):
    """Id of the session this transcript was forked or resumed from, or None. A transcript also
    names itself here once it has been compacted; that is not a parent."""
    found = None
    own = os.path.basename(path)[:-len(".jsonl")]
    for line in open(path):
        if '"derived-from"' in line:
            for other in json.loads(line).get("sessions", []):
                if other.get("id") != own:
                    found = other.get("id")
    return found


def sid_of(path):
    return os.path.basename(path)[:-len(".jsonl")]


sessions.sort(key=started)
# chains: a session's own transcript followed by the transcripts that continue it.
by_id = {sid_of(p): p for p in sessions}
root_of = {}
for path in sessions:
    sid, seen_ids = sid_of(path), set()
    while parent(by_id[sid]) in by_id and sid not in seen_ids:
        seen_ids.add(sid)
        sid = parent(by_id[sid])
    root_of[path] = sid
chains = []
for path in sessions:
    if sid_of(path) == root_of[path]:
        chains.append([path] + [p for p in sessions if p != path and root_of[p] == root_of[path]])
FIELDS = ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens")


def usage(chain):
    """{(where, model): [input, cache write, cache read, output]} for a session and its subagents."""
    total = {}
    files, names = [], set()
    for session in chain:
        files.append(("main", session))
        for f in sorted(glob.glob(session[:-len(".jsonl")] + "/subagents/*.jsonl")):
            if os.path.basename(f) not in names:  # a continued session carries copies of the earlier agents
                names.add(os.path.basename(f))
                files.append(("subagents", f))
    seen = {}  # a streamed reply is logged several times, and again in a continued session: the last record wins
    for where, path in files:
        for line in open(path):
            try:
                d = json.loads(line)
            except ValueError:
                continue
            m = d.get("message") if d.get("type") == "assistant" else None
            if isinstance(m, dict) and m.get("usage"):
                key = (m.get("id"), d.get("requestId"))
                seen[key] = (seen[key][0] if key in seen else where, m.get("model"), m["usage"])
    for where, model, u in seen.values():
        row = total.setdefault((where, model), [0, 0, 0, 0])
        for i, f in enumerate(FIELDS):
            row[i] += u.get(f) or 0
    return total


def ccusage_costs():
    """{session id: {model: cost in USD}} from ccusage, or {} if it is not installed."""
    if not shutil.which("ccusage"):
        return {}
    try:
        data = json.loads(subprocess.run(["ccusage", "session", "--json"], capture_output=True, text=True, timeout=120).stdout)
        return {s["period"]: {b["modelName"]: b["cost"] for b in s["modelBreakdowns"]} for s in data["session"]}
    except Exception:
        return {}


def usage_rows(chain, costs):
    """[[model, used by, input, cache write, cache read, output, cost or None], ...] for one session."""
    per_model = {}
    for (where, model), row in sorted(usage(chain).items()):
        entry = per_model.setdefault(model, {"where": [], "row": [0, 0, 0, 0]})
        entry["where"].append(where)
        entry["row"] = [a + b for a, b in zip(entry["row"], row)]
    rows = []
    for model, entry in sorted(per_model.items(), key=lambda kv: -kv[1]["row"][3]):
        found = [costs[sid_of(p)][model] for p in chain if model in costs.get(sid_of(p), {})]
        if any(entry["row"]):
            rows.append([model, " + ".join(entry["where"])] + entry["row"] + [sum(found) if found else None])
    return rows


def usage_section(records):
    costs = any(r[6] is not None for rec in records for r in rec["usage"])
    n = lambda v: "{:,}".format(v)
    lines = ["## Token usage", "",
             "Counted from the session transcripts when each session was last written. \"Cache write\" and \"cache",
             "read\" are input tokens stored in and served from the prompt cache; most input is cache reads,",
             "because each step re-reads the conversation so far."]
    lines += ["Cost is the `ccusage` tool's estimate at API list prices, not an amount billed.", ""] if costs else [""]
    lines += ["| Session | Model | Used by | Input | Cache write | Cache read | Output |" + (" Est. cost |" if costs else ""),
              "|---|---|---|---:|---:|---:|---:|" + ("---:|" if costs else "")]
    grand, grand_cost = [0, 0, 0, 0], 0.0
    for number, rec in enumerate(records, 1):
        for row in rec["usage"]:
            grand = [a + b for a, b in zip(grand, row[2:6])]
            grand_cost += row[6] or 0.0
            lines.append("| %d | %s | %s | %s |" % (number, row[0], row[1], " | ".join(n(v) for v in row[2:6]))
                         + ((" $%.2f |" % row[6] if row[6] is not None else " n/a |") if costs else ""))
    lines.append("| **All** | | | %s |" % " | ".join("**%s**" % n(v) for v in grand) + (" **$%.2f** |" % grand_cost if costs else ""))
    return lines + [""]


agents = {}
for session in sessions:
    for meta in glob.glob(session[:-len(".jsonl")] + "/subagents/*.meta.json"):
        d = json.load(open(meta))
        agents[os.path.basename(meta)[len("agent-"):-len(".meta.json")]] = (d["description"], d.get("model", ""))


def scrub(s):
    s = re.sub(r"[\w.+-]+@[\w-]+\.[\w.-]+",
               lambda m: m.group(0) if m.group(0).startswith("noreply@") else "[email removed]", s)
    s = s.replace(home, "~").replace("-home-%s-" % user, "-home-user-")
    s = re.sub(r"toolu_\w+", "[id]", s)
    for word in extra:
        s = re.sub("(?i)" + re.escape(word.strip()), "[employer]", s)
    return re.sub(r"/tmp/claude-\d+/s/\d+", "/tmp/claude-session", s)


def fence(s):
    f = "````"
    while f in s:
        f += "`"
    return f + "text\n" + s.strip() + "\n" + f


HEAD = ["# Build ledger", "",
       "Every conversation that produced this game, exported from the Claude Code session transcripts,",
       "one section per session in the order they happened. It starts with setting up the Blender MCP",
       "server and modelling the lighthouse and avatars (kept in a separate repo), then covers building",
       "the game itself.", "",
       "- **Prompts** are the human's messages, verbatim.",
       "- **Claude** entries are the assistant's replies, verbatim.",
       "- Tool calls are reduced to one line each; their output is omitted.",
       "- Briefs given to subagents and the reports they sent back are in collapsed sections.",
       "- Email addresses, home paths and internal ids have been scrubbed. Model reasoning is not included.", ""]
out = []
tools = []
n = 0


def flush():
    if tools:
        out.append("<details><summary>%d tool call%s</summary>\n" % (len(tools), "s" if len(tools) > 1 else ""))
        out.extend("- " + t for t in tools)
        out.append("\n</details>\n")
        tools.clear()


def prompt(txt):
    global n
    txt = re.sub(r"<(system-reminder|ide_\w+)>.*?</\1>", "", txt, flags=re.S).strip()
    txt = re.sub(r"\[Image: source: [^\]]*\]", "[attached: a screenshot of the editor's file explorer]", txt)
    if not txt:
        return
    if txt.startswith("[attached:") and out[-1].startswith("---\n\n### Prompt"):
        out[-1] += ">\n> " + txt + "\n"
        return
    flush()
    n += 1
    out.append("---\n\n### Prompt %d\n\n" % n + "\n".join("> " + x for x in scrub(txt).split("\n")) + "\n")


def write_session(chain):
    """The ledger text of one session: its own transcript and those that continue it."""
    global out, n
    out, n = [], 0
    done = set()  # a continued session repeats the earlier records under new ids
    for session in chain:
        for line in open(session):
            d = json.loads(line)
            t = d.get("type")
            if t in ("user", "assistant", "attachment", "system") and d.get("timestamp"):
                key = (t, d["timestamp"], json.dumps(d.get("message") or d.get("attachment") or d.get("subtype"), sort_keys=True))
                if key in done:
                    continue
                done.add(key)
            if t == "system" and d.get("subtype") == "compact_boundary":
                flush()
                out.append("---\n\n*The conversation was compacted here: the assistant continued from a summary of everything above.*\n")
                continue
            if t == "attachment":  # a message the human sent while the assistant was mid-task
                att = d.get("attachment") or {}
                if att.get("type") == "queued_command" and (att.get("origin") or {}).get("kind") == "human":
                    prompt("\n\n".join(x.get("text", "") for x in att.get("prompt", []) if isinstance(x, dict)) + "\n\n(sent while the assistant was working)")
                continue
            if t not in ("user", "assistant") or d.get("isCompactSummary"):
                continue
            ct = d["message"].get("content")
            if isinstance(ct, str):
                m = re.search(r'<agent-message from="(\w+)">\s*(.*?)\s*</agent-message>', ct, re.S)
                if m:
                    flush()
                    desc, model = agents.get(m.group(1), ("subagent", ""))
                    out.append("<details><summary>Subagent report: %s (%s)</summary>\n\n" % (desc, model) + fence(scrub(m.group(2))) + "\n\n</details>\n")
                    continue
                m = re.search(r"The user sent a new message while you were working:\s*(.*?)\s*\n\s*This is how Claude Code surfaces", ct, re.S)
                if m:
                    prompt(m.group(1))
                continue
            if t == "user":  # one prompt per message, even when it carries several text parts
                texts = [b for b in ct if b.get("type") == "text"]
                if len(texts) > 1:
                    ct = [{"type": "text", "text": "\n\n".join(b["text"] for b in texts)}] + [b for b in ct if b.get("type") != "text"]
            for b in ct:
                k = b.get("type")
                if k == "text":
                    txt = b["text"].strip()
                    if t == "user":
                        m = re.search(r"The user sent a new message while you were working:\s*(.*?)\s*\n\s*This is how Claude Code surfaces", txt, re.S)
                        prompt(m.group(1) if m else txt)
                    elif txt:
                        flush()
                        out.append("**Claude:**\n\n" + scrub(txt) + "\n")
                elif k == "tool_use":
                    i, name = b["input"], b["name"]
                    if name == "Agent":
                        flush()
                        out.append("<details><summary>Subagent brief: %s (%s)</summary>\n\n" % (i.get("description", ""), i.get("model") or i.get("subagent_type", "default"))
                                   + fence(scrub(i.get("prompt", ""))) + "\n\n</details>\n")
                    else:
                        x = i.get("description") or i.get("file_path") or i.get("query") or i.get("skill") or ""
                        tools.append(scrub(("`%s` %s" % (name, x)).strip()))
    flush()
    return "\n".join(out).strip("\n"), n


MARK = "<!-- session %s -->"
PROMPT = re.compile(r"(?m)^(---\n\n### Prompt )\d+$")
state_path = os.path.join(os.path.dirname(out_path), "ledger_sessions.json")
records = json.load(open(state_path)) if os.path.exists(state_path) else []
old = open(out_path).read() if os.path.exists(out_path) else ""
for rec in records:  # what the ledger already holds, by session key
    at = old.find(MARK % rec["key"])
    end = min([x for x in (old.find("\n## Session ", at), old.find("\n*The ledger ends here", at)) if x >= 0] or [len(old)])
    rec["text"] = old[at + len(MARK % rec["key"]):end].strip("\n") if at >= 0 else None
records = [r for r in records if r["text"] is not None]
costs = ccusage_costs()
for chain in chains:
    key = hashlib.sha256(sid_of(chain[0]).encode()).hexdigest()[:12]
    text, prompts = write_session(chain)
    rec = next((r for r in records if r["key"] == key), None)
    if rec and rec["prompts"] > prompts:
        print("kept session of %s as it is: the ledger has %d prompts, its transcript now %d" % (rec["started"][:10], rec["prompts"], prompts), file=sys.stderr)
        continue
    if not rec:
        rec = {"key": key}
        records.append(rec)
    rows = usage_rows(chain, costs)
    if not costs and rec.get("usage"):  # no ccusage this time: keep the cost figures already there
        known = {r[0]: r[6] for r in rec["usage"]}
        rows = [r[:6] + [known.get(r[0])] for r in rows]
    rec.update(started=started(chain[0]), prompts=prompts, usage=rows, text=text)
records.sort(key=lambda r: r["started"])
missing = [r for r in records if r["key"] not in [hashlib.sha256(sid_of(c[0]).encode()).hexdigest()[:12] for c in chains]]
for rec in missing:
    print("kept session of %s as it is: its transcript was not given" % rec["started"][:10], file=sys.stderr)
doc = HEAD + usage_section(records)
for number, rec in enumerate(records, 1):
    doc.append("## Session %d · %s\n\n%s\n\n%s\n" % (number, rec["started"][:10], MARK % rec["key"], rec["text"]))
doc.append("*The ledger ends here: this last prompt is the request that produced this version of the file.*\n")
count = [0]


def number_prompt(m):
    count[0] += 1
    return m.group(1) + str(count[0])


doc = PROMPT.sub(number_prompt, "\n".join(doc))
if old and count[0] < len(PROMPT.findall(old)):
    sys.exit("refusing to write: the ledger would shrink from %d prompts to %d" % (len(PROMPT.findall(old)), count[0]))
open(out_path, "w").write(doc)
json.dump([{k: v for k, v in r.items() if k != "text"} for r in records], open(state_path, "w"), indent=1)
open(state_path, "a").write("\n")
print("%d sessions, %d prompts" % (len(records), count[0]))
