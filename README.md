# oxsv

**xsv, mass assembly.**

Drop-in replacement for [xsv](https://github.com/BurntSushi/xsv). Zero dependencies. SIMD-native. Single binary.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![x86-64](https://img.shields.io/badge/arch-x86--64-blue.svg)]()
[![NASM](https://img.shields.io/badge/asm-NASM-red.svg)](https://nasm.us)

## Why

Your 8GB CSV crashed VSCode. Excel can't open it. pandas ate 16GB of RAM and died.

oxsv processes it in 0.3 seconds using 4MB of memory.

## Benchmark (8GB CSV, ~100M rows)

| Tool       | count  | search  | Binary size |
|:-----------|:-------|:--------|:------------|
| pandas     | ~60s   | ~60s    | ~30MB+deps  |
| awk        | ~30s   | ~45s    | ~600KB      |
| xsv (Rust) | ~3s    | ~8s     | 5.9MB       |
| **oxsv**   | **0.3s** | **2.8s** | **52KB** |

## Install

```bash
make && sudo make install
```

Requires: `nasm`, `gcc`, Linux x86-64.

## Usage

```bash
oxsv count huge.csv                             # count rows
oxsv headers huge.csv                           # show column names
oxsv head -n 20 huge.csv                        # first 20 rows
oxsv select name,email huge.csv                 # extract columns
oxsv search -s status "active" huge.csv         # filter rows
oxsv search -s name "田中" huge.csv              # UTF-8 works
oxsv stats huge.csv                             # column statistics
oxsv frequency -s status huge.csv               # value counts
oxsv sort -s amount -N huge.csv                 # numeric sort
oxsv index huge.csv                             # build index → fast slice
oxsv slice -i 99999000 -l 100 huge.csv          # instant with index
```

Pipe from S3:

```bash
aws s3 cp s3://bucket/huge.csv - | oxsv search --no-mmap -s status "active"
```

## How It Works

**mmap** -- The file is memory-mapped, not loaded. Physical RAM usage stays
in single-digit megabytes regardless of file size. A 64GB CSV on a 4GB
machine works fine.

**AVX2** -- Delimiters are scanned 32 bytes at a time using SIMD instructions.
On DDR4-3200, this saturates memory bandwidth at ~30GB/s. That's the theoretical
floor -- oxsv gets close.

**No runtime** -- The C layer parses arguments. Everything that touches your data
is hand-written x86-64 assembly. No libc in the hot path, no allocator, no GC.

## Architecture

```
main.c          argument parsing only (never touches file data)
oxsv.asm        mmap + CPUID dispatch
cmd/*.asm       one file per subcommand
core/*.asm      SIMD scanner, CSV parser, buffered I/O, syscall wrappers
```

Binary is ~52KB. That's smaller than this README.

## Flags

| Flag          | Short | Description                          |
|:--------------|:------|:-------------------------------------|
| `--delimiter` | `-d`  | Field delimiter (default: `,`)       |
| `--quote`     | `-q`  | Enable quoted field parsing          |
| `--no-headers`| `-n`  | File has no header row               |
| `--output`    | `-o`  | Write to file instead of stdout      |
| `--no-mmap`   |       | Read from stdin/pipe                 |

## Index

```bash
oxsv index huge.csv       # creates huge.csv.idx in same directory
```

With an index, `slice` and `tail` are O(1). Without it, they stream.
If the source file changes, the index is silently ignored.

## UTF-8

oxsv assumes UTF-8. SIMD scans for ASCII delimiters (`,` `\n` `"`) which
never appear inside UTF-8 multibyte sequences. Japanese, emoji, whatever -- it
just works.

Shift_JIS is not supported. `iconv -f SHIFT_JIS -t UTF-8` first.

## xsv Compatibility

oxsv implements the core xsv commands with the same names and similar flags.
Differences:

- `search` uses exact match by default (xsv uses regex)
- `join`, `sample`, `split`, `flatten`, `table` are not implemented

## License

MIT. Copyright (c) 2026 rxxuzi.

## Acknowledgments

- [xsv](https://github.com/BurntSushi/xsv) by BurntSushi -- command interface design
- [zani](https://github.com/rxxuzi/zani) -- core module reuse