# Benchmarks

Basic benchmarks comparing oxsv against xsv. See below for details.

## Command-level: oxsv vs xsv (1GB CSV, 6.27M rows, 18 columns)

Environment: WSL2, Intel Core, DDR4-3200.
Test file generated with `python3 test/gen.py 1G`.

```
command       oxsv          xsv           speedup
count         0.17s         13.14s        76x
headers       0.002s        0.044s        22x
head          0.002s        0.023s        12x
select        0.82s         19.27s        24x
search        1.31s         25.63s        20x
frequency     1.14s         29.17s        26x
index         1.11s         14.22s        13x
stats         12.97s        74.25s        5.7x
sort          2.15s         47.58s        22x
fmt           2.43s         37.26s        15x
```

All 10 commands faster than xsv. Range: 5.7x -- 76x.

## SIMD microbenchmark: ASM vs naive C (16MB buffer)

Measures oxsv's core ASM functions against scalar C equivalents.
Built with `gcc -O2`. See `test/bench.c`.

```
function                    ASM           C             speedup
scan_count_byte (16MB)      8.9 GB/s      3.3 GB/s      2.7x
scan_find_byte  (16MB)      11.3 GB/s     2.3 GB/s      5.0x
scan_find_byte  (early)     8 ns          88 ns         10.8x
parse_get_field (160B)      ~20 ns        ~50 ns        ~2.5x
```

## Binary size

```
oxsv        27 KB     (stripped)
xsv         4.8 MB    (stripped)
ratio       178x
```

### Details

The purpose of these benchmarks is to provide a rough estimate of oxsv's
performance relative to xsv and to catch significant regressions.

The `count` command is the fastest because it only scans for newlines (0x0A)
using AVX2 VPCMPEQB + POPCNT -- no field parsing, no output formatting.
This is why the 76x speedup is so large: xsv still parses every CSV record.

`headers` and `head` use lazy mmap (no MAP_POPULATE) since they only touch
the first few lines. This avoids prefaulting the entire file and keeps
latency under 2ms even on multi-GB files.

The SIMD microbenchmark isolates the core scan/parse functions from I/O
overhead. The "early" find_byte test places the target at offset 200 (typical
CSV line length) to measure short-scan latency rather than throughput.

Reproduce:

```bash
make release
python3 test/gen.py 1G              # generate test/bench_1G.csv
bash test/bench.sh                  # command-level benchmarks
gcc -O2 -Wall -I./include -o test/bench test/bench.c $(ls out/obj/*.o | grep -v main.o)
./test/bench                        # SIMD microbenchmarks
```
