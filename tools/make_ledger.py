#!/usr/bin/env python3
"""Rebuilds docs/LEDGER.md from a Claude Code session transcript.

    python3 tools/make_ledger.py PATH/TO/SESSION.jsonl [docs/LEDGER.md]

The session file lives under ~/.claude/projects/<project>/<session-id>.jsonl, with subagent
metadata in the folder of the same name next to it. Email addresses, the home path and internal
ids are scrubbed. Extra words to remove (e.g. an employer's name) can be given, comma-separated,
in the LEDGER_SCRUB environment variable.
"""
import glob, json, os, re, sys

session = sys.argv[1]
out_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(__file__), "../docs/LEDGER.md")
home = os.path.expanduser("~")
user = os.path.basename(home)
extra = [w for w in os.environ.get("LEDGER_SCRUB", "").split(",") if w.strip()]

agents = {}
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
       "This is the conversation that produced this game, exported from the Claude Code session",
       "transcript. It starts with setting up the Blender MCP server and modelling the lighthouse and",
       "avatars (kept in a separate repo), then covers building the game itself.", "",
       "- **Prompts** are the human's messages, verbatim.",
       "- **Claude** entries are the assistant's replies, verbatim.",
       "- Tool calls are reduced to one line each; their output is omitted.",
       "- Briefs given to subagents and the reports they sent back are in collapsed sections.",
       "- Email addresses, home paths and internal ids have been scrubbed. Model reasoning is not included.", ""]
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
    if txt.startswith("[attached:") and out[-1].startswith("---\n\n## Prompt"):
        out[-1] += ">\n> " + txt + "\n"
        return
    flush()
    n += 1
    out.append("---\n\n## Prompt %d\n\n" % n + "\n".join("> " + x for x in scrub(txt).split("\n")) + "\n")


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
