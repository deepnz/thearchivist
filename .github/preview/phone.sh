#!/bin/bash
# Plays the phone: waits for the address, then uses the page behind it.
for _ in $(seq 600); do [ -s /tmp/shots/url.txt ] && break; sleep 1; done
u=$(cat /tmp/shots/url.txt); echo "TRACE phone at ${u%/*}/…"
echo "TRACE page: $(curl -sS -m 10 -o /tmp/page.html -w '%{http_code} %{size_download} %{content_type}' "$u"), title $(grep -c '<h1>The Archivist' /tmp/page.html)"
echo "TRACE wrong code: $(curl -sS -m 10 -o /dev/null -w '%{http_code}' "${u%/*}/nope")"
echo "TRACE file: $(curl -sS -m 10 "$u/library.csv" | tee /tmp/library.csv | wc -l) lines"; head -3 /tmp/library.csv
echo "TRACE import: $(printf 'Forrest Gump (1994)\nThe Godfather (1972)\nBreaking Bad, Season 3\nNo Such Film At All (1931)\n' | curl -sS -m 10 --data-binary @- "$u/wanted")"
