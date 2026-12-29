#!/bin/sh
# Plays a ticket that waits for review, straight from its own folder: no git needed.
#   tools/play.sh                  which tickets are waiting
#   tools/play.sh 19               play ticket 19, in the situation its agent prepared
#   tools/play.sh 19 slide_dodge   in another situation (a recipe in sandbox/recipes)
#   tools/play.sh 19 menu          the normal game, from the main menu
here=$(dirname "$0")
[ $# -gt 0 ] || exec "$here/ticket.sh" status --review
exec "$here/ticket.sh" play "$@"
