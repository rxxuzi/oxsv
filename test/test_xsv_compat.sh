#!/bin/bash
# SPDX-License-Identifier: MIT
# Compatibility test: diff oxsv output against xsv

OXSV=./out/oxsv
XSV=xsv
FIX=test/fixtures
PASS=0
FAIL=0
SKIP=0

# check xsv is available
if ! command -v $XSV &>/dev/null; then
	echo "[test_xsv_compat] SKIP: xsv not found"
	exit 0
fi

check() {
	local desc="$1"
	local oxsv_out="$2"
	local xsv_out="$3"
	if [ "$oxsv_out" = "$xsv_out" ]; then
		PASS=$((PASS + 1))
	else
		echo "  FAIL: $desc"
		echo "    oxsv: $(echo "$oxsv_out" | head -3)"
		echo "    xsv:  $(echo "$xsv_out" | head -3)"
		FAIL=$((FAIL + 1))
	fi
}

echo "[test_xsv_compat]"

# --- count ---
check "count simple" \
	"$($OXSV count $FIX/simple.csv)" \
	"$($XSV count $FIX/simple.csv)"

check "count crlf" \
	"$($OXSV count $FIX/crlf.csv)" \
	"$($XSV count $FIX/crlf.csv)"

check "count header_only" \
	"$($OXSV count $FIX/header_only.csv)" \
	"$($XSV count $FIX/header_only.csv)"

check "count -n" \
	"$($OXSV count -n $FIX/simple.csv)" \
	"$($XSV count --no-headers $FIX/simple.csv)"

# --- headers (normalize whitespace: oxsv uses tab, xsv uses multi-space) ---
check "headers simple" \
	"$($OXSV headers $FIX/simple.csv | sed 's/\t/ /g' | tr -s ' ')" \
	"$($XSV headers $FIX/simple.csv | sed 's/\t/ /g' | tr -s ' ')"

# --- head ---
check "head default" \
	"$($OXSV head $FIX/simple.csv)" \
	"$($XSV slice --len 10 $FIX/simple.csv)"

check "head -n 2" \
	"$($OXSV head -n 2 $FIX/simple.csv)" \
	"$($XSV slice --len 2 $FIX/simple.csv)"

# --- select ---
check "select by name" \
	"$($OXSV select name,status $FIX/simple.csv)" \
	"$($XSV select name,status $FIX/simple.csv)"

check "select by index" \
	"$($OXSV select 1,3 $FIX/simple.csv)" \
	"$($XSV select 1,3 $FIX/simple.csv)"

# --- slice ---
check "slice -i 0" \
	"$($OXSV slice -i 0 $FIX/simple.csv)" \
	"$($XSV slice --start 0 $FIX/simple.csv)"

check "slice -i 1 -l 1" \
	"$($OXSV slice -i 1 -l 1 $FIX/simple.csv)" \
	"$($XSV slice --start 1 --len 1 $FIX/simple.csv)"

# --- sort ---
check "sort -s name" \
	"$($OXSV sort -s name $FIX/simple.csv)" \
	"$($XSV sort --select name $FIX/simple.csv)"

check "sort -s id -N" \
	"$($OXSV sort -s id -N $FIX/simple.csv)" \
	"$($XSV sort --select id --numeric $FIX/simple.csv)"

# --- fmt ---
check "fmt -t" \
	"$($OXSV fmt -t $FIX/simple.csv)" \
	"$($XSV fmt --out-delimiter $'\t' $FIX/simple.csv)"

echo "  $PASS passed, $FAIL failed, $SKIP skipped"
[ $FAIL -eq 0 ]
