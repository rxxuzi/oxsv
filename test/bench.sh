#!/bin/bash
# SPDX-License-Identifier: MIT
# Benchmark oxsv vs xsv / wc / awk

set -e
OXSV=./out/oxsv
XSV=xsv
BENCH_DIR=test
CSV="$BENCH_DIR/bench_5_000_000.csv"
ROWS=5000000

# generate if missing
if [ ! -f "$CSV" ]; then
	echo "Generating benchmark CSV (~500M)..."
	python3 test/gen.py 500M -o "$CSV"
fi

SIZE=$(stat -c%s "$CSV" 2>/dev/null || stat -f%z "$CSV" 2>/dev/null)
SIZE_MB=$((SIZE / 1024 / 1024))
echo "=== Benchmark: ${SIZE_MB}MB, ~${ROWS} rows ==="
echo ""

run() {
	local label="$1"
	shift
	# warmup
	"$@" >/dev/null 2>&1 || true
	# timed run (3 iterations, report best)
	local best=999999
	for i in 1 2 3; do
		local t
		t=$( { time "$@" >/dev/null 2>&1; } 2>&1 | grep real | sed 's/real\t//' )
		# parse time: Xm Y.ZZZs
		local mins secs ms
		mins=$(echo "$t" | sed 's/m.*//')
		secs=$(echo "$t" | sed 's/.*m//' | sed 's/s//')
		ms=$(echo "$mins $secs" | awk '{printf "%d", ($1 * 60 + $2) * 1000}')
		if [ "$ms" -lt "$best" ]; then
			best=$ms
		fi
	done
	printf "  %-30s %6d ms\n" "$label" "$best"
}

# --- count ---
echo "--- count ---"
run "oxsv count" $OXSV count "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv count" $XSV count "$CSV"
fi
run "wc -l" wc -l "$CSV"
echo ""

# --- headers ---
echo "--- headers ---"
run "oxsv headers" $OXSV headers "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv headers" $XSV headers "$CSV"
fi
echo ""

# --- head ---
echo "--- head ---"
run "oxsv head -n 100" $OXSV head -n 100 "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv slice --len 100" $XSV slice --len 100 "$CSV"
fi
echo ""

# --- select ---
echo "--- select ---"
run "oxsv select name,status" $OXSV select name,status "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv select name,status" $XSV select name,status "$CSV"
fi
echo ""

# --- search ---
echo "--- search ---"
run "oxsv search -s status active" $OXSV search -s status active "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv search -s status active" $XSV search -s status active "$CSV"
fi
echo ""

# --- stats ---
echo "--- stats ---"
run "oxsv stats -s stars" $OXSV stats -s stars "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv stats -s stars" $XSV stats -s stars "$CSV"
fi
echo ""

# --- frequency ---
echo "--- frequency ---"
run "oxsv frequency -s status" $OXSV frequency -s status "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv frequency -s status" $XSV frequency -s status "$CSV"
fi
echo ""

# --- index ---
echo "--- index ---"
rm -f "${CSV}.idx"
run "oxsv index" $OXSV index "$CSV"
if command -v $XSV &>/dev/null; then
	rm -f "${CSV}.idx"
	run "xsv index" $XSV index "$CSV"
fi
rm -f "${CSV}.idx"
echo ""

# --- sort ---
echo "--- sort ---"
run "oxsv sort -s name" $OXSV sort -s name "$CSV"
if command -v $XSV &>/dev/null; then
	run "xsv sort -s name" $XSV sort -s name "$CSV"
fi
echo ""

echo "=== Done ==="
