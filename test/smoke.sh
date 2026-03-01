#!/bin/bash
# Quick smoke test for all commands
set -e
OXSV=./out/oxsv
FIX=test/fixtures

echo "=== count ==="
$OXSV count $FIX/simple.csv

echo "=== headers ==="
$OXSV headers $FIX/simple.csv

echo "=== head ==="
$OXSV head $FIX/simple.csv

echo "=== head -n 2 ==="
$OXSV head -n 2 $FIX/simple.csv

echo "=== tail ==="
$OXSV tail $FIX/simple.csv

echo "=== tail -n 1 ==="
$OXSV tail -n 1 $FIX/simple.csv

echo "=== select name,status ==="
$OXSV select name,status $FIX/simple.csv

echo "=== select 1,3 ==="
$OXSV select 1,3 $FIX/simple.csv

echo "=== search -s status active ==="
$OXSV search -s status active $FIX/simple.csv

echo "=== search -s name --sub li ==="
$OXSV search -s name --sub li $FIX/simple.csv

echo "=== index ==="
$OXSV index $FIX/simple.csv
ls -la $FIX/simple.csv.idx

echo "=== slice -i 1 -l 1 ==="
$OXSV slice -i 1 -l 1 $FIX/simple.csv

echo "=== slice -i 0 ==="
$OXSV slice -i 0 $FIX/simple.csv

echo "=== stats ==="
$OXSV stats $FIX/simple.csv

echo "=== stats -s id ==="
$OXSV stats -s id $FIX/simple.csv

echo "=== frequency -s status ==="
$OXSV frequency -s status $FIX/simple.csv

echo "=== frequency -s status -l 1 ==="
$OXSV frequency -s status -l 1 $FIX/simple.csv

echo "=== freq alias ==="
$OXSV freq -s status $FIX/simple.csv

echo "=== sort -s name ==="
$OXSV sort -s name $FIX/simple.csv

echo "=== sort -s id -N ==="
$OXSV sort -s id -N $FIX/simple.csv

echo "=== sort -s id -N -R ==="
$OXSV sort -s id -N -R $FIX/simple.csv

echo "=== fmt -t ==="
$OXSV fmt -t $FIX/simple.csv

echo "=== cat ==="
$OXSV cat $FIX/simple.csv $FIX/simple.csv

echo "=== help ==="
$OXSV help 2>&1 | head -3

# cleanup
rm -f $FIX/simple.csv.idx

echo ""
echo "All smoke tests passed!"
