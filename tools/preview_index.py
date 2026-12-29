#!/usr/bin/env python3
"""Writes the page that lists the open previews. Used by publish_pages.sh.

    MAX=5 KEEP=<issue> preview_index.py <file with one preview.json per line> <index.html to write>

Prints the issue numbers that are over the limit, oldest first; they are left out of the page. KEEP is never one of them.
"""
import html, json, os, sys

previews = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
previews.sort(key=lambda p: (str(p["issue"]) == os.environ.get("KEEP"), p["date"]))
over = max(0, len(previews) - int(os.environ.get("MAX", "5")))
for p in previews[:over]:
    print(p["issue"])

rows = []
for p in sorted(previews[over:], key=lambda p: p["date"], reverse=True):
    link = "%d/%s" % (p["issue"], "?sandbox=" + p["recipe"] if p["recipe"] else "")
    rows.append('<li><a href="%s"><b>#%d</b> %s</a><small>%s, <a href="%d/">normal game</a></small></li>' % (
        html.escape(link, quote=True), p["issue"], html.escape(p["title"] or "untitled"),
        html.escape(p["date"][:16].replace("T", " ") + " UTC"
                    + (", opens the situation " + p["recipe"] if p["recipe"] else "")), p["issue"]))
page = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Neon Arena: previews</title>
<style>
body { background: #0b0f1c; color: #cfe; font: 16px/1.5 sans-serif; max-width: 44rem; margin: 3rem auto; padding: 0 1rem }
a { color: #4be1ff } li { margin: 0 0 1.2rem } small { display: block; color: #89a } ul { list-style: none; padding: 0 }
</style></head><body>
<h1>Neon Arena: previews</h1>
<p>Unfinished changes to try out. They disappear once decided on. <a href="../">The released game</a></p>
%s
</body></html>
""" % ("<ul>\n%s\n</ul>" % "\n".join(rows) if rows else "<p>No open previews.</p>")
open(sys.argv[2], "w", encoding="utf-8").write(page)
