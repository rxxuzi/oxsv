#!/usr/bin/env python3
"""
oxsv test CSV generator.

Usage:
    python gen.py 500M
    python gen.py 2G
    python gen.py 4G
    python gen.py 100M -o test.csv
    python gen.py all
"""

import csv, io, os, sys, random, time

SEED = 0x6F787376  # "oxsv"

# --- data pools ---

NAMES = [
    "Linus Torvalds", "Ken Thompson", "Dennis Ritchie", "Brian Kernighan",
    "Rob Pike", "Theo de Raadt", "Richard Stallman", "Guido van Rossum",
    "Bjarne Stroustrup", "John Carmack", "Terry Davis", "Fabrice Bellard",
    "Alan Turing", "Grace Hopper", "Ada Lovelace", "Margaret Hamilton",
    "Barbara Liskov", "Frances Allen", "Hedy Lamarr", "Radia Perlman",
    "Donald Knuth", "Edsger Dijkstra", "Tony Hoare", "Leslie Lamport",
    "Niklaus Wirth", "Doug McIlroy", "Bill Joy", "Andy Tanenbaum",
    "Peter Thiel", "Steve Wozniak", "Steve Jobs", "Aaron Swartz",
    "T.Fukuda",
]

HANDLES = [
    "torvalds", "ken", "dmr", "bwk", "robpike", "deraadt", "rms",
    "gvanrossum", "stroustrup", "carmack", "terrydavis", "bellard",
    "turing", "ghopper", "adalovelace", "mhamilton",
    "liskov", "fallen", "hedylamarr", "rperlman",
    "knuth", "dijkstra", "thoare", "lamport",
    "nwirth", "mcilroy", "billjoy", "ast",
    "thiel", "woz", "sjobs", "aaronsw",
    "rxxuzi",
]

DOMAINS = [
    "kernel.org", "bell-labs.com", "mit.edu", "openbsd.org",
    "gnu.org", "python.org", "stanford.edu", "ietf.org",
    "acm.org", "ieee.org", "cs.utexas.edu", "cam.ac.uk",
    "ethz.ch", "protonmail.ch", "riseup.net", "sr.ht",
    "rxxuzi.com",
]

LANGS = [
    "C", "Rust", "Go", "Python", "Java", "Haskell", "OCaml", "Lisp",
    "Forth", "Perl", "Lua", "Zig", "Nim", "Assembly", "Erlang", "Scala",
    "C++", "Ruby", "Clojure", "Scheme", "APL", "Prolog", "Ada", "Pascal",
]

OSES = [
    "OpenBSD", "FreeBSD", "NetBSD", "Debian", "Arch", "Gentoo", "NixOS",
    "Alpine", "Void", "Plan 9", "TempleOS", "Haiku", "Minix", "Redox",
]

EDITORS = [
    "vim", "neovim", "emacs", "ed", "acme", "kakoune", "helix",
    "micro", "nano", "sam", "vis", "mg", "nvi", "joe",
]

LICENSES = [
    "MIT", "BSD-2", "BSD-3", "ISC", "Apache-2.0", "GPL-2.0", "GPL-3.0",
    "AGPL-3.0", "LGPL-2.1", "MPL-2.0", "Unlicense", "CC0-1.0", "WTFPL",
    "0BSD", "Artistic-2.0", "Zlib",
]
LICENSE_WEIGHTS = [25, 10, 10, 8, 12, 8, 5, 3, 3, 4, 5, 3, 2, 1, 0.5, 0.5]

PROJECTS = [
    "kernel", "compiler", "database", "webserver", "allocator", "shell",
    "editor", "debugger", "profiler", "fuzzer", "linker", "bootloader",
    "filesystem", "scheduler", "hypervisor", "assembler", "disassembler",
    "parser", "interpreter", "vm", "emulator", "driver", "firewall",
    "proxy", "crawler", "indexer", "hasher", "compressor", "encryptor",
    "rasterizer", "raytracer", "synthesizer",
]

STATUSES = ["active", "archived", "wip", "abandoned", "forked"]
STATUS_WEIGHTS = [45, 20, 20, 10, 5]

TAGS_POOL = [
    "systems", "networking", "crypto", "graphics", "audio", "embedded",
    "distributed", "realtime", "security", "privacy", "performance",
    "minimalist", "educational", "research", "experimental", "production",
    "unix", "posix", "simd", "lockfree", "zerocopy", "nostd",
]

DESCS = [
    "",
    "",
    "",
    "minimal implementation",
    "work in progress",
    "do not use in production",
    "faster than you think",
    "no dependencies",
    "written in a weekend",
    "inspired by Plan 9",
    "because why not",
    "proof of concept",
    "needs more tests",
    "surprisingly useful",
    "zero allocation hot path",
    "mmap all the things",
    "SIMD goes brrrr",
    "this replaces 10k lines of Java",
    "built for fun, stayed for performance",
    "the code is the documentation",
]

# --- row generator ---

def make_row(rid, rng):
    idx = rng.randint(0, len(NAMES) - 1)
    name = NAMES[idx]
    handle = HANDLES[idx] + str(rng.randint(1, 9999))
    email = f"{handle}@{rng.choice(DOMAINS)}"
    lang = rng.choice(LANGS)
    os_name = rng.choice(OSES)
    editor = rng.choice(EDITORS)
    license_ = rng.choices(LICENSES, weights=LICENSE_WEIGHTS, k=1)[0]
    project = rng.choice(PROJECTS)
    status = rng.choices(STATUSES, weights=STATUS_WEIGHTS, k=1)[0]

    # stars: power law distribution
    r = rng.random()
    if r < 0.6:
        stars = rng.randint(0, 10)
    elif r < 0.85:
        stars = rng.randint(10, 100)
    elif r < 0.95:
        stars = rng.randint(100, 1000)
    elif r < 0.99:
        stars = rng.randint(1000, 10000)
    else:
        stars = rng.randint(10000, 100000)

    # lines of code
    r = rng.random()
    if r < 0.3:
        loc = rng.randint(50, 500)
    elif r < 0.7:
        loc = rng.randint(500, 5000)
    elif r < 0.9:
        loc = rng.randint(5000, 50000)
    else:
        loc = rng.randint(50000, 500000)

    commits = rng.randint(1, 5000) if rng.random() > 0.02 else ""

    # lat/lon for numeric precision tests
    lat = f"{rng.uniform(-90.0, 90.0):.6f}" if rng.random() > 0.05 else ""
    lon = f"{rng.uniform(-180.0, 180.0):.6f}" if lat else ""

    # tags: 0-3 semicolon-separated
    n_tags = rng.choices([0, 1, 2, 3], weights=[15, 40, 30, 15], k=1)[0]
    tags = ";".join(rng.sample(TAGS_POOL, min(n_tags, len(TAGS_POOL))))

    # date: 2005-01-01 to 2026-02-28
    days = rng.randint(0, 7729)
    y = 2005 + days // 365
    m = (days % 365) // 30 + 1
    d = (days % 365) % 30 + 1
    if m > 12: m = 12
    if d > 28: d = 28
    created = f"{y:04d}-{m:02d}-{d:02d}"

    desc = rng.choice(DESCS)

    return [
        str(rid),       # id
        name,           # name
        handle,         # handle
        email,          # email
        lang,           # language
        os_name,        # os
        editor,         # editor
        license_,       # license
        project,        # project
        status,         # status
        str(stars),     # stars
        str(loc),       # lines_of_code
        str(commits) if commits else "",  # commits (nullable)
        lat,            # latitude (nullable)
        lon,            # longitude (nullable)
        tags,           # tags
        created,        # created_at
        desc,           # description (nullable, variable length)
    ]

HEADER = [
    "id", "name", "handle", "email", "language", "os", "editor",
    "license", "project", "status", "stars", "lines_of_code",
    "commits", "latitude", "longitude", "tags", "created_at",
    "description",
]

# --- generator ---

def parse_size(s):
    s = s.strip().upper()
    if s.endswith("G"):   return int(s[:-1]) * 1024 ** 3
    elif s.endswith("M"): return int(s[:-1]) * 1024 ** 2
    elif s.endswith("K"): return int(s[:-1]) * 1024
    else:                 return int(s)

def generate(target, path, seed=SEED):
    rng = random.Random(seed)
    written = 0
    rid = 1
    avg = 160
    est = target // avg

    print(f"  {path} (~{target / 1024**3:.1f}G, ~{est:,} rows)")
    t0 = time.time()

    with open(path, "w", newline="", buffering=64*1024*1024) as f:
        w = csv.writer(f, quoting=csv.QUOTE_MINIMAL)
        w.writerow(HEADER)
        written += len(",".join(HEADER)) + 1
        last = t0

        while written < target:
            buf = io.StringIO()
            bw = csv.writer(buf, quoting=csv.QUOTE_MINIMAL)
            n = min(100_000, max(1, (target - written) // avg))

            for _ in range(n):
                bw.writerow(make_row(rid, rng))
                rid += 1

            chunk = buf.getvalue()
            f.write(chunk)
            written += len(chunk.encode("utf-8"))

            now = time.time()
            if now - last > 5.0:
                pct = min(100.0, written / target * 100)
                speed = written / (now - t0) / 1024**2
                print(f"    {pct:5.1f}%  {rid-1:>12,} rows  {speed:.0f} MB/s")
                last = now

    elapsed = time.time() - t0
    actual = os.path.getsize(path)
    print(f"    done: {rid-1:,} rows, {actual/1024**3:.2f}G, {elapsed:.1f}s")

# --- main ---

PRESETS = {
    "500M": (500  * 1024**2, "bench_500M.csv"),
    "1G":   (1024 * 1024**2, "bench_1G.csv"),
    "2G":   (2    * 1024**3, "bench_2G.csv"),
    "4G":   (4    * 1024**3, "bench_4G.csv"),
    "8G":   (8    * 1024**3, "bench_8G.csv"),
}

def main():
    if len(sys.argv) < 2:
        print("usage: python gen.py <size|all> [-o path]")
        print()
        print("  python gen.py 500M          bench_500M.csv")
        print("  python gen.py 2G            bench_2G.csv")
        print("  python gen.py 100M -o t.csv custom output")
        print("  python gen.py all           500M + 1G + 2G + 4G + 8G")
        sys.exit(1)

    arg = sys.argv[1].upper()
    out = None
    if "-o" in sys.argv:
        out = sys.argv[sys.argv.index("-o") + 1]

    if arg == "ALL":
        targets = list(PRESETS.values())
    elif arg in PRESETS:
        size, default_path = PRESETS[arg]
        targets = [(size, out or default_path)]
    else:
        try:
            size = parse_size(arg)
            targets = [(size, out or f"bench_{sys.argv[1].lower()}.csv")]
        except ValueError:
            print(f"unknown size: {arg}")
            sys.exit(1)

    print(f"oxsv bench gen (seed=0x{SEED:08x})")
    for size, path in targets:
        generate(size, path)

    print()
    for _, path in targets:
        if os.path.exists(path):
            sz = os.path.getsize(path)
            print(f"  {path}: {sz/1024**3:.2f}G")

if __name__ == "__main__":
    main()
