#!/bin/bash
# SPDX-License-Identifier: MIT
# Tests for oxsv headers

OXSV=./out/oxsv
FIX=test/fixtures
PASS=0
FAIL=0

check() {
	local desc="$1" expected="$2" actual="$3"
	if [ "$expected" = "$actual" ]; then
		PASS=$((PASS + 1))
	else
		echo "  FAIL: $desc"
		echo "    expected: $(echo "$expected" | head -5)"
		echo "    actual:   $(echo "$actual" | head -5)"
		FAIL=$((FAIL + 1))
	fi
}

echo "[test_headers]"

# simple CSV
expected=$(printf '1\tid\n2\tname\n3\tstatus')
actual=$($OXSV headers $FIX/simple.csv)
check "simple.csv" "$expected" "$actual"

# CRLF (should strip CR)
actual=$($OXSV headers $FIX/crlf.csv)
check "crlf.csv" "$expected" "$actual"

# japanese headers
expected_jp=$(printf '1\tid\n2\t名前\n3\t状態')
actual=$($OXSV headers $FIX/japanese.csv)
check "japanese.csv" "$expected_jp" "$actual"

# empty file should error
$OXSV headers $FIX/empty.csv >/dev/null 2>&1
if [ $? -ne 0 ]; then
	PASS=$((PASS + 1))
else
	echo "  FAIL: empty.csv should return error"
	FAIL=$((FAIL + 1))
fi

echo "  $PASS passed, $FAIL failed"
[ $FAIL -eq 0 ]
