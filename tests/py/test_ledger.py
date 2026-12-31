"""Tests of the build ledger's script, on made-up conversations.

    python3 -m unittest discover -s tests/py
"""
import contextlib, io, json, os, re, shutil, sys, tempfile, unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
import ledger_pages as pages
import make_ledger as ledger

TITLES = {"7": {"title": "Make the door open", "state": "closed"}, "8": {"title": "A | in a title", "state": "open"}}
HOME = "/home/someone"


class Talk:
    """Writes a transcript of a made-up conversation."""

    def __init__(self, folder, sid, day=1):
        self.folder, self.sid, self.lines, self.day, self.count = folder, sid, [], day, 0

    def record(self, kind, **more):
        self.count += 1
        when = "2026-01-%02dT%02d:%02d:%02d.000Z" % (self.day, self.count // 3600, self.count // 60 % 60, self.count % 60)
        self.lines.append(dict(type=kind, timestamp=when, **more))
        return self

    def ask(self, text):
        return self.record("user", message={"role": "user", "content": [{"type": "text", "text": text}]})

    def reply(self, *blocks, model="claude-opus-5-6", usage=(10, 20, 30, 40)):
        content = [{"type": "text", "text": b} if isinstance(b, str) else b for b in blocks]
        use = dict(zip(ledger.FIELDS, usage))
        return self.record("assistant", requestId="r%s%d" % (self.sid, self.count),
                           message={"id": "m%s%d" % (self.sid, self.count), "model": model, "usage": use, "content": content})

    def launch(self, use, agent, description, prompt, tokens=(1, 2, 3, 4), after=60):
        """An Agent call, the subagent's own transcript, its report and its completion notice."""
        self.reply({"type": "tool_use", "id": use, "name": "Agent", "input": {"description": description, "prompt": prompt, "subagent_type": "general-purpose"}})
        folder = os.path.join(self.folder, self.sid, "subagents")
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "agent-%s.meta.json" % agent), "w") as f:
            json.dump({"agentType": "general-purpose", "description": description, "toolUseId": use, "model": "opus"}, f)
        own = Talk(folder, "agent-" + agent, self.day)
        own.reply({"type": "tool_use", "id": use + "x", "name": "Bash", "input": {"command": "ls"}}, usage=tokens).save()
        self.record("user", message={"role": "user", "content": '<agent-message from="%s">\nreport of %s\n</agent-message>' % (agent, agent)})
        return self.notice(agent, after)

    def notice(self, agent, ran):
        return self.record("user", message={"role": "user", "content": "<task-notification><task-id>%s</task-id><status>completed</status>"
                                            "<usage><tool_uses>1</tool_uses><duration_ms>%d</duration_ms></usage></task-notification>" % (agent, ran * 1000)})

    def bash(self, use, command, result=""):
        self.reply({"type": "tool_use", "id": use, "name": "Bash", "input": {"command": command, "description": "run it"}})
        return self.record("user", message={"role": "user", "content": [{"type": "tool_result", "tool_use_id": use, "content": result}]})

    def save(self):
        with open(os.path.join(self.folder, self.sid + ".jsonl"), "w") as f:
            f.writelines(json.dumps(line) + "\n" for line in self.lines)
        return self


class LedgerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp)
        self.talks, self.docs = os.path.join(self.tmp, "talks"), os.path.join(self.tmp, "docs")
        os.makedirs(self.talks)
        os.makedirs(self.docs)
        self.scrub = ledger.Scrubber(["kate", "AcmeCorp"], home=HOME)

    def run_script(self, source=None, notes=None):
        """One run on every transcript there is. Returns the files written."""
        with contextlib.redirect_stderr(io.StringIO()) as self.said:
            paths = [os.path.join(self.talks, n) for n in sorted(os.listdir(self.talks)) if n.endswith(".jsonl")]
            state = ledger.update(paths, source or self.docs, self.scrub)
            files = pages.render(state, TITLES, notes or {}, self.scrub, "2026-01-01")
            self.assertEqual(pages.broken_links(files), [])
            ledger.write(files, self.docs, self.scrub)
        return files

    def prompts(self):
        """{number: (file, text)} as they stand on disk."""
        found = {}
        for name in sorted(os.listdir(os.path.join(self.docs, "ledger"))):
            with open(os.path.join(self.docs, "ledger", name)) as f:
                for n, text in re.findall(r"(?m)^### Prompt (\d+)\n\n((?:>.*\n)+)", f.read()):
                    self.assertNotIn(int(n), found)
                    found[int(n)] = (name, text)
        return found

    def talk(self, sid="one", prompts=4, size=10, day=1):
        t = Talk(self.talks, sid, day)
        for i in range(1, prompts + 1):
            t.ask("%s asks %d" % (sid, i)).reply("Answer %d. " % i + "word " * size)
        return t


class Parts(LedgerTest):
    def test_splits_by_size_and_day(self):
        t = self.talk(prompts=6, size=100)
        t.day = 2
        t.ask("next day").reply("Good morning.").save()
        with mock.patch.object(pages, "PART_BYTES", 1200):
            self.run_script()
        where = {n: name for n, (name, _) in self.prompts().items()}
        self.assertEqual(where, {1: "session-1-2026-01-01.md", 2: "session-1-2026-01-01.md", 3: "session-1-2026-01-01-2.md", 4: "session-1-2026-01-01-2.md",
                                 5: "session-1-2026-01-01-3.md", 6: "session-1-2026-01-01-3.md", 7: "session-1-2026-01-02.md"})

    def test_prompts_keep_number_and_part_when_the_ledger_grows(self):
        one = self.talk("one", 3, 100).save()
        two = self.talk("two", 2, 100, day=2).save()
        with mock.patch.object(pages, "PART_BYTES", 1200):
            self.run_script()
            before = self.prompts()
            self.assertEqual(sorted(before), [1, 2, 3, 4, 5])
            one.reply("a very long afterthought " * 200)  # the last prompt's part is now far too full
            one.ask("one goes on").reply("Yes.").save()
            two.ask("two goes on").reply("Yes.").save()
            self.run_script()
        after = self.prompts()
        self.assertEqual({n: after[n] for n in before}, before)
        self.assertIn("one goes on", after[6][1])
        self.assertIn("two goes on", after[7][1])

    def test_a_run_without_news_changes_nothing(self):
        self.talk().save()
        self.assertEqual(self.run_script(), self.run_script())

    def test_a_long_prompt_is_cut_into_pages_and_read_back(self):
        code = "\n".join('  "key %d": 1,' % i for i in range(400))
        t = self.talk(prompts=1)
        t.ask("Look:\n\n```json\n{\n%s\n}\n```\n\nThat was it." % code).reply("\n\n".join("Paragraph %d" % i for i in range(300))).save()
        with mock.patch.object(pages, "PART_BYTES", 1500), mock.patch.object(pages, "PAGE_BYTES", 2000):
            files = self.run_script()
            names = [n for n in files if "-more-" in n]
            self.assertGreater(len(names), 3)
            self.assertTrue(all(len(files[n]) < 3000 for n in names))
            block = pages.load(self.docs)["sessions"][0]["blocks"][2]
        self.assertIn("\n".join("> " + line for line in code.split("\n")), block)
        self.assertIn("\n\n".join("Paragraph %d" % i for i in range(300)), block)
        self.assertNotIn(pages.REOPENED, block)

    def test_counts_add_up(self):
        self.talk("one", 5).save()
        self.talk("two", 3, day=2).save()
        front = self.run_script()["LEDGER.md"]
        self.assertIn("**8 prompts** in 2 sessions", front)
        spans = re.findall(r"\| \[2026[^|]*\| (\d+)–(\d+) \|", front)
        self.assertEqual(sum(int(b) - int(a) + 1 for a, b in spans), 8)


class OnlyGrows(LedgerTest):
    def test_a_deleted_or_cut_transcript_loses_nothing(self):
        one, two = self.talk("one", 4), self.talk("two", 3, day=2)
        one.launch("toolu_1", "aa1", "Ticket 7 door", "You build ticket #7").save()
        two.save()
        self.run_script()
        before, usage = self.prompts(), self.read("ledger/USAGE.md")
        os.remove(os.path.join(self.talks, "one.jsonl"))
        shutil.rmtree(os.path.join(self.talks, "one"))
        two.lines = two.lines[:2]
        two.save()
        self.run_script()
        self.assertEqual(self.prompts(), before)
        self.assertEqual(self.read("ledger/USAGE.md"), usage)
        self.assertIn("transcript was not given", self.said.getvalue())
        self.assertIn("its transcript now 1", self.said.getvalue())

    def test_replies_cut_off_after_the_last_prompt_are_kept(self):
        t = self.talk(prompts=2, size=300).save()
        self.run_script()
        t.lines.pop()
        t.save()
        self.run_script()
        self.assertIn("Answer 2.", self.read("ledger/session-1-2026-01-01.md"))

    def test_deleted_subagent_transcripts_keep_their_figures(self):
        self.talk(prompts=1).launch("toolu_1", "aa1", "Ticket 7 door", "x", tokens=(1, 2, 3, 4000)).save()
        self.run_script()
        shutil.rmtree(os.path.join(self.talks, "one"))
        self.run_script()
        self.assertIn("4,000", self.read("ledger/USAGE.md"))
        self.assertIn("4,", self.read("LEDGER.md"))

    def test_a_continuation_is_the_same_session_even_without_its_origin(self):
        one = self.talk("one", 3).save()
        self.run_script()
        two = Talk(self.talks, "two")
        two.lines = [{"type": "derived-from", "sessions": [{"id": "one"}, {"id": "two"}]}] + one.lines
        two.count = one.count
        two.ask("from the other account").reply("Hello.").save()
        for gone in (False, True):
            if gone:
                os.remove(os.path.join(self.talks, "one.jsonl"))
            self.run_script()
            self.assertEqual(sorted(self.prompts()), [1, 2, 3, 4])

    def test_refuses_when_the_state_is_missing(self):
        self.talk().save()
        self.run_script()
        os.remove(os.path.join(self.docs, "ledger_sessions.json"))
        with self.assertRaises(SystemExit):
            self.run_script()

    def read(self, name):
        with open(os.path.join(self.docs, name)) as f:
            return f.read()


OLD = """# Build ledger

## Token usage

## Session 1 · 2026-01-01

<!-- session %s -->

---

### Prompt 1

> gone one asks 1
>
> with a second line

**Claude:**

An answer.

---

### Prompt 2

> gone one asks 2

**Claude:**

## Session notes

Words.

## Session 2 · 2026-01-02

<!-- session %s -->

---

### Prompt 3

> two asks 1

**Claude:**

Answer 1. word word word word word word word word word word

*The ledger ends here: this last prompt is the request that produced this version of the file.*
"""


class Migration(LedgerTest):
    def test_takes_over_a_single_file(self):
        keys = ledger.digest("gone", 12), ledger.digest("two", 12)
        old = OLD.replace("## Session notes", "## Notes") % keys
        usage = [["claude-opus-5-6", "main", 1, 2, 3, 4, 0.5]]
        with open(os.path.join(self.docs, "LEDGER.md"), "w") as f:
            f.write(old)
        with open(os.path.join(self.docs, "ledger_sessions.json"), "w") as f:
            json.dump([{"key": keys[0], "started": "2026-01-01T00:00:00Z", "prompts": 2, "usage": usage},
                       {"key": keys[1], "started": "2026-01-02T00:00:00Z", "prompts": 1, "usage": usage}], f)
        self.talk("two", 2, day=2).save()  # went on since; the transcript of "gone" is no longer there
        files = self.run_script()
        self.assertEqual(sorted(self.prompts()), [1, 2, 3, 4])
        self.assertEqual(self.prompts()[1], ("session-1-2026-01-01.md", "> gone one asks 1\n>\n> with a second line\n"))
        self.assertEqual(pages.verify(old, pages.load(self.docs), self.scrub), (3, 3, 0, 3))
        self.assertIn("$0.50", files["LEDGER.md"])
        self.assertEqual(self.run_script(), files)

    def test_verify_notices_a_missing_and_a_changed_prompt(self):
        self.talk("two", 2).save()
        self.run_script()
        state = pages.load(self.docs)
        old = "---\n\n### Prompt 1\n\n> two asks 1\n\nx\n\n---\n\n### Prompt 2\n\n> two asked 2\n\n---\n\n### Prompt 9\n\n> two asks 2\n"
        self.assertEqual(pages.verify(old, state, self.scrub)[:3], (3, 1, 1))


class Index(LedgerTest):
    def build(self):
        t = Talk(self.talks, "one")
        url = "https://github.com/%s/issues/8" % pages.REPO
        t.ask("start on the door").launch("toolu_1", "aa1", "Ticket 7 door", "You build ticket #7, see also #8", tokens=(100, 200, 300, 400))
        t.reply("The door (#7) opens. Shall I merge #7?")
        t.ask("Yes").bash("toolu_2", "cd x && tools/ticket.sh merge 7")
        t.ask("also write up the title thing").bash("toolu_3", "gh issue create --title x", url)
        t.launch("toolu_4", "aa2", "Fix | the title", "You build ticket #8", tokens=(1, 2, 3, 4), after=90)
        t.reply("Blender #7 is another repo's.")
        t.ask("approve 8, merge it").reply("Done.").save()
        return self.run_script(notes={"tickets": {"7": "It went <well>."}})

    def test_tickets(self):
        page = self.build()["ledger/TICKETS.md"]
        seven, eight = page[page.index("## Ticket 7"):page.index("## Ticket 8")], page[page.index("## Ticket 8"):page.index("## By cost")]
        self.assertIn("*It went \\<well\\>.*", seven)
        self.assertIn("[Prompt 1](session-1-2026-01-01.md#prompt-1) · work on it began: “start on the door”", seven)
        self.assertIn("[Prompt 2](session-1-2026-01-01.md#prompt-2) · answered a question about it: “Yes”", seven)
        self.assertIn("merge run [2]", seven)
        self.assertNotIn("Prompt 3", seven)
        self.assertNotIn("[3]", seven)
        self.assertIn("**A \\| in a title** · open", eight)
        self.assertIn("[Prompt 3](session-1-2026-01-01.md#prompt-3) · had it written up", eight)
        self.assertIn("[Prompt 4](session-1-2026-01-01.md#prompt-4) · approved, merged or closed it", eight)

    def test_subagent_rows_add_up(self):
        self.build()
        state = pages.load(self.docs)
        agents = state["sessions"][0]["agents"]
        self.assertEqual([a["ticket"] for a in agents], [7, 8])
        self.assertEqual([a["seconds"] for a in agents], [60, 90])
        self.assertEqual([a["tools"] for a in agents], [1, 1])
        self.assertEqual(pages.tokens(agents), [101, 202, 303, 404])
        counted = ledger.count_usage([os.path.join(self.talks, "one.jsonl")])
        self.assertEqual([sum(r[i] for (who, _), r in counted.items() if who) for i in range(4)], pages.tokens(agents))
        self.assertAlmostEqual(pages.cost(agents), (101 * 4 + 202 * 5 + 303 * 0.2 + 404 * 20) / 1e6)
        self.assertIn("| **All** |  |  |  |  | **101** | **202** | **303** | **404** |", self.read_usage())
        whole = [sum(row[i] for row in state["sessions"][0]["usage"]) for i in range(2, 6)]
        self.assertEqual(whole, [sum(r[i] for r in counted.values()) for i in range(4)])

    def read_usage(self):
        with open(os.path.join(self.docs, "ledger/USAGE.md")) as f:
            return f.read()

    def test_tables_have_equal_columns(self):
        for name, text in self.build().items():
            if name.endswith(".md"):
                for block in re.findall(r"(?:^\|.*\n)+", text, re.M):
                    widths = {len(re.findall(r"(?<!\\)\|", line)) for line in block.splitlines()}
                    self.assertEqual(len(widths), 1, block)

    def test_a_longer_copy_of_a_subagent_counts(self):
        one = self.talk("one", 1).launch("toolu_1", "aa1", "Door", "x").save()
        two = Talk(self.talks, "two")
        two.lines = [{"type": "derived-from", "sessions": [{"id": "one"}]}] + one.lines
        two.save()
        folder = os.path.join(self.talks, "two", "subagents")
        shutil.copytree(os.path.join(self.talks, "one", "subagents"), folder)
        with open(os.path.join(folder, "agent-aa1.jsonl"), "a") as f:
            f.write(json.dumps({"type": "assistant", "requestId": "later", "message": {"id": "later", "model": "claude-opus-5-6",
                                "usage": {"output_tokens": 1000}, "content": []}}) + "\n")
        self.run_script()
        self.assertEqual(pages.tokens(pages.load(self.docs)["sessions"][0]["agents"]), [1, 2, 3, 1004])

    def test_active_time(self):
        self.assertEqual(ledger.active_time([]), (None, 0))
        self.assertEqual(ledger.active_time([(1000, 100), (1200, 300)]), (300, 1))   # the same stretch, reported twice
        self.assertEqual(ledger.active_time([(1000, 100), (2000, 300)]), (400, 2))   # sent another message later

    def test_ticket_commands(self):
        self.assertEqual(ledger.ticket_commands("export A=b; tools/ticket.sh start 7 --blender && /x/ticket.sh pr 8"), [("start", 7), ("pr", 8)])
        self.assertEqual(ledger.ticket_commands("for t in 7 8; do tools/ticket.sh merge $t; done"), [("merge", 7), ("merge", 8)])
        self.assertEqual(ledger.ticket_commands("cat > x <<'EOF'\ntools/ticket.sh merge 7\nEOF\necho use ticket.sh drop 8"), [])

    def test_prices(self):
        use = {"input_tokens": 1_000_000, "cache_creation_input_tokens": 1_000_000, "cache_creation": {"ephemeral_1h_input_tokens": 400_000}}
        self.assertAlmostEqual(ledger.list_cost("claude-opus-5-6", use), 4 + 0.6 * 5 + 0.4 * 8)
        self.assertAlmostEqual(ledger.list_cost("claude-haiku-5-5", {"input_tokens": 100_000}), 0.01)
        self.assertAlmostEqual(ledger.list_cost("claude-haiku-5-5", {"input_tokens": 200_000}), 0.10)
        self.assertIsNone(ledger.list_cost("some-other-model", use))


class Private(LedgerTest):
    def test_scrubs_every_file(self):
        secret = "mail a.b@example.org from /home/someone/x or /home/other/y at 192.168.3.4, 10.0.0.7 and 172.20.1.1. Kate of acmecorp"
        self.talk(prompts=1).ask("#7 " + secret).launch("toolu_1", "aa1", "Ticket 7 " + secret, secret).reply(secret).save()
        files = self.run_script(notes={"tickets": {"7": secret}})
        for name, text in files.items():
            for word in ("example.org", "someone", "/home/", "192.168.3", "10.0.0", "172.20", "Kate", "acmecorp", "toolu_"):
                self.assertNotIn(word, text, name)

    def test_whole_words(self):
        self.assertEqual(self.scrub("skated by Skates, Kate's and kate; myKate"), "skated by Skates, [employer]'s and [employer]; my[employer]")
        self.assertEqual(self.scrub("192.168.x.x, 127.0.0.1, 1.10.2.3.4, /home/user/a and noreply@anthropic.com"),
                         "192.168.x.x, 127.0.0.1, 1.10.2.3.4, /home/user/a and noreply@anthropic.com")

    def test_self_check_names_the_line_and_not_the_content(self):
        text = "fine\nwrite to a.b@example.org\n/home/other/y\n10.1.2.3\nKate"
        found = self.scrub.leaks("x.md", text)
        self.assertEqual([f.split(": ")[0] for f in found], ["x.md:2", "x.md:3", "x.md:4", "x.md:5"])
        with self.assertRaises(SystemExit) as stop:
            ledger.write({"x.md": text}, self.docs, self.scrub)
        self.assertNotIn("example", str(stop.exception))
        self.assertFalse(os.path.exists(os.path.join(self.docs, "x.md")))


class Links(unittest.TestCase):
    def test_broken_links_are_found(self):
        files = {"A.md": "# Top\n[ok](b/B.md#some-heading) [bad](b/B.md#other) [gone](C.md) [out](https://example.org)", "b/B.md": "## Some heading\n[up](../A.md#top)"}
        self.assertEqual(pages.broken_links(files), ["A.md: C.md", "A.md: b/B.md#other"])


if __name__ == "__main__":
    unittest.main()
