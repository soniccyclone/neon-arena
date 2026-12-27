#!/usr/bin/env python3
"""Rebuilds docs/LEDGER.md from Claude Code session transcripts.

    python3 tools/make_ledger.py SESSIONS... [-o docs/LEDGER.md]

Each SESSIONS argument is a session file (`<session-id>.jsonl`) or a Claude Code project folder
(`~/.claude/projects/<project>/`), in which case every session in it is used. Sessions are written
in the order they started. Subagent metadata is read from the folder named after each session.

The ledger opens with a token usage table: tokens per model for each session, counted from the
transcripts (main conversation plus its subagents). If the `ccusage` tool is installed, its cost
estimate is added; that is an estimate at API list prices, not a bill.

Email addresses, the home path and internal ids are scrubbed. Extra words to remove (e.g. an
employer's name) go one per line in `.ledger-scrub` at the repo root (not committed), or
comma-separated in the LEDGER_SCRUB environment variable.
"""
import glob, json, os, re, shutil, subprocess, sys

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


sessions.sort(key=started)
FIELDS = ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens")


def usage(session):
    """{(where, model): [input, cache write, cache read, output]} for a session and its subagents."""
    total = {}
    files = [("main", session)] + [("subagents", f) for f in glob.glob(session[:-len(".jsonl")] + "/subagents/*.jsonl")]
    for where, path in files:
        seen = {}  # a streamed reply is logged several times; the last record per request has the totals
        for line in open(path):
            try:
                d = json.loads(line)
            except ValueError:
                continue
            m = d.get("message") if d.get("type") == "assistant" else None
            if isinstance(m, dict) and m.get("usage"):
                seen[(m.get("id"), d.get("requestId"))] = (m.get("model"), m["usage"])
        for model, u in seen.values():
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


def usage_section():
    costs = ccusage_costs()
    n = lambda v: "{:,}".format(v)
    lines = ["## Token usage", "",
             "Counted from the session transcripts when this file was generated. \"Cache write\" and \"cache",
             "read\" are input tokens stored in and served from the prompt cache; most input is cache reads,",
             "because each step re-reads the conversation so far."]
    lines += ["Cost is the `ccusage` tool's estimate at API list prices, not an amount billed.", ""] if costs else [""]
    lines += ["| Session | Model | Used by | Input | Cache write | Cache read | Output |" + (" Est. cost |" if costs else ""),
              "|---|---|---|---:|---:|---:|---:|" + ("---:|" if costs else "")]
    grand, grand_cost = [0, 0, 0, 0], 0.0
    for number, session in enumerate(sessions, 1):
        sid = os.path.basename(session)[:-len(".jsonl")]
        per_model = {}
        for (where, model), row in sorted(usage(session).items()):
            entry = per_model.setdefault(model, {"where": [], "row": [0, 0, 0, 0]})
            entry["where"].append(where)
            entry["row"] = [a + b for a, b in zip(entry["row"], row)]
        for model, entry in sorted(per_model.items(), key=lambda kv: -kv[1]["row"][3]):
            cost = costs.get(sid, {}).get(model)
            grand = [a + b for a, b in zip(grand, entry["row"])]
            grand_cost += cost or 0.0
            lines.append("| %d | %s | %s | %s |" % (number, model, " + ".join(entry["where"]), " | ".join(n(v) for v in entry["row"]))
                         + ((" $%.2f |" % cost if cost is not None else " n/a |") if costs else ""))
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


out = ["# Build ledger", "",
       "Every conversation that produced this game, exported from the Claude Code session transcripts,",
       "one section per session in the order they happened. It starts with setting up the Blender MCP",
       "server and modelling the lighthouse and avatars (kept in a separate repo), then covers building",
       "the game itself.", "",
       "- **Prompts** are the human's messages, verbatim.",
       "- **Claude** entries are the assistant's replies, verbatim.",
       "- Tool calls are reduced to one line each; their output is omitted.",
       "- Briefs given to subagents and the reports they sent back are in collapsed sections.",
       "- Email addresses, home paths and internal ids have been scrubbed. Model reasoning is not included.", ""]
out += usage_section()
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


for number, session in enumerate(sessions, 1):
    flush()
    out.append("## Session %d · %s\n" % (number, started(session)[:10]))
    for line in open(session):
        d = json.loads(line)
        t = d.get("type")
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
out.append("*The ledger ends here: this last prompt is the request that produced this version of the file.*\n")
open(out_path, "w").write("\n".join(out))
