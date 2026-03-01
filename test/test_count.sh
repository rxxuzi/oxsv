#!/bin/bash
# SPDX-License-Identifier: MIT
# Tests for oxsv count

OXSV=./out/oxsv
FIX=test/fixtures
PASS=0
FAIL=0

check() {
	local desc="$1" expected="$2" actual="$3"
	if [ "$expected" = "$actual" ]; then
		PASS=$((PASS + 1))
	else
		echo "  FAIL: $desc (expected '$expected', got '$actual')"
		FAIL=$((FAIL + 1))
	fi
}

echo "[test_count]"

# normal CSV: 3 data rows
check "simple.csv" "3" "$($OXSV count $FIX/simple.csv)"

# -n flag: count all lines including header
check "simple.csv -n" "4" "$($OXSV count -n $FIX/simple.csv)"

# empty file
check "empty.csv" "0" "$($OXSV count $FIX/empty.csv)"

# no trailing newline
check "no_newline.csv" "2" "$($OXSV count $FIX/no_newline.csv)"

# CRLF line endings
check "crlf.csv" "3" "$($OXSV count $FIX/crlf.csv)"

# header only (1 line)
check "header_only.csv" "0" "$($OXSV count $FIX/header_only.csv)"

# japanese UTF-8
check "japanese.csv" "3" "$($OXSV count $FIX/japanese.csv)"

echo "  $PASS passed, $FAIL failed"
[ $FAIL -eq 0 ]
