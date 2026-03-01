# oxsv Usage

## Synopsis

```
oxsv [global-flags] <command> [options] <file>
```

## Global Flags

These go **before** the command name.

| Flag          | Description                            |
|:--------------|:---------------------------------------|
| `-d CHAR`     | Field delimiter (default: `,`)         |
| `-n`          | No header row -- treat first row as data |
| `-o FILE`     | Write output to file instead of stdout |
| `--no-mmap`   | Streaming read (for pipes/stdin)       |
| `-v`          | Show version and license               |
| `-h`          | Show help                              |

```bash
# tab-delimited input
oxsv -d $'\t' count data.tsv

# no header row
oxsv -n count raw.csv

# pipe from stdin
cat data.csv | oxsv --no-mmap count

# output to file
oxsv -o result.csv select name,email data.csv
```

---

## Commands

### count

Count data rows (excludes header).

```
oxsv count <file>
oxsv -n count <file>      # header row counted as data
```

```bash
$ oxsv count users.csv
42
```

---

### headers

Show column names with 1-based index.

```
oxsv headers <file>
```

```bash
$ oxsv headers users.csv
1	id
2	name
3	email
4	status
```

---

### head

Print first N rows (default: 10).

```
oxsv head [-n NUM] <file>
```

| Flag     | Description                  |
|:---------|:-----------------------------|
| `-n NUM` | Number of data rows to print |

```bash
$ oxsv head -n 3 users.csv
id,name,email,status
1,alice,alice@example.com,active
2,bob,bob@example.com,inactive
3,carol,carol@example.com,active
```

---

### tail

Print last N rows (default: 10).

```
oxsv tail [-n NUM] <file>
```

| Flag     | Description                  |
|:---------|:-----------------------------|
| `-n NUM` | Number of data rows to print |

If an `.idx` index file exists, tail is O(1). Otherwise it streams.

```bash
$ oxsv tail -n 2 users.csv
id,name,email,status
41,yuki,yuki@example.com,active
42,zara,zara@example.com,inactive
```

---

### select

Extract columns by name or 1-based index.

```
oxsv select <cols> <file>
```

Columns are comma-separated. Names and indices can be mixed.

```bash
# by name
$ oxsv select name,status users.csv
name,status
alice,active
bob,inactive

# by index (1-based)
$ oxsv select 1,3 users.csv
id,email
1,alice@example.com
2,bob@example.com

# max 64 columns
```

---

### search

Filter rows matching a condition.

```
oxsv search -s COL [mode] PATTERN <file>
```

| Flag      | Description                     |
|:----------|:--------------------------------|
| `-s COL`  | Column to search (required)     |
| `--sub`   | Substring match                 |
| `--gt`    | Numeric: field > pattern        |
| `--lt`    | Numeric: field < pattern        |
| `--ge`    | Numeric: field >= pattern       |
| `--le`    | Numeric: field <= pattern       |

Default is exact match.

```bash
# exact match
$ oxsv search -s status active users.csv

# substring
$ oxsv search -s name --sub ali users.csv

# numeric filter
$ oxsv search -s age --ge 18 users.csv

# UTF-8 works
$ oxsv search -s name "田中" users.csv
```

---

### slice

Extract a range of rows.

```
oxsv slice -i START [-l LEN] <file>
```

| Flag       | Description                           |
|:-----------|:--------------------------------------|
| `-i START` | Starting row index, 0-based (required)|
| `-l LEN`   | Number of rows (default: all remaining)|

With an `.idx` index file, slice is O(1).

```bash
$ oxsv slice -i 100 -l 5 users.csv
id,name,email,status
101,user101,...
102,user102,...
103,user103,...
104,user104,...
105,user105,...
```

---

### index

Build a row offset index for fast random access.

```
oxsv index <file>
```

Creates `<file>.idx` in the same directory. The index stores byte
offsets for every row plus the source file's size and mtime. If the
source file changes, the stale index is silently ignored.

```bash
$ oxsv index huge.csv          # creates huge.csv.idx
$ oxsv slice -i 999999 -l 1 huge.csv   # instant
```

---

### stats

Show column statistics.

```
oxsv stats [-s COL] <file>
```

| Flag     | Description                              |
|:---------|:-----------------------------------------|
| `-s COL` | Column name (default: all columns)       |

Output columns: `field`, `type`, `min`, `max`, `mean`, `count`, `nullcount`.

Integer columns get min/max/mean. Unicode columns show `--` for those.

```bash
$ oxsv stats -s age users.csv
field	type	min	max	mean	count	nullcount
age	Integer	18	65	34	42	0

$ oxsv stats users.csv
field	type	min	max	mean	count	nullcount
id	Integer	1	42	21	42	0
name	Unicode	--	--	--	42	0
email	Unicode	--	--	--	42	0
status	Unicode	--	--	--	42	0
```

---

### frequency

Count unique values in a column.

```
oxsv frequency -s COL [-l N] [--asc] <file>
```

| Flag     | Description                                     |
|:---------|:------------------------------------------------|
| `-s COL` | Column name (required)                           |
| `-l N`   | Show top N values (default: all)                 |
| `--asc`  | Sort ascending by count (default: descending)    |

Alias: `freq`

```bash
$ oxsv frequency -s status users.csv
field	value	count
status	active	28
status	inactive	14

$ oxsv freq -s status -l 1 users.csv
field	value	count
status	active	28
```

---

### sort

Sort rows by a column.

```
oxsv sort -s COL [-N] [-R] <file>
```

| Flag     | Description                              |
|:---------|:-----------------------------------------|
| `-s COL` | Column to sort by (required)             |
| `-N`     | Numeric sort (default: lexicographic)    |
| `-R`     | Reverse (descending)                     |

```bash
# alphabetical
$ oxsv sort -s name users.csv

# numeric descending
$ oxsv sort -s age -N -R users.csv
```

---

### fmt

Reformat CSV with a different delimiter.

```
oxsv fmt [-t] [--out-delimiter CHAR] <file>
```

| Flag                  | Description                          |
|:----------------------|:-------------------------------------|
| `-t`                  | Output as tab-separated              |
| `--out-delimiter CHAR`| Set output delimiter                 |

```bash
# CSV to TSV
$ oxsv fmt -t data.csv > data.tsv

# CSV to pipe-separated
$ oxsv fmt --out-delimiter '|' data.csv
```

---

### cat

Concatenate multiple CSV files.

```
oxsv cat <file1> [file2] ...
```

First file is output in full. Subsequent files skip the header row
(assuming identical schema). With `-n`, all content is output as-is.

```bash
$ oxsv cat jan.csv feb.csv mar.csv > q1.csv
```

---

## Recipes

### Pipe from S3

```bash
aws s3 cp s3://bucket/huge.csv - | oxsv --no-mmap search -s status active
```

### TSV input

```bash
oxsv -d $'\t' select name,age data.tsv
```

### Chain with other tools

```bash
# count active users
oxsv search -s status active users.csv | oxsv --no-mmap count

# top 5 most common cities
oxsv frequency -s city -l 5 users.csv
```

### Large file workflow

```bash
# build index once
oxsv index huge.csv

# instant random access
oxsv slice -i 5000000 -l 100 huge.csv
oxsv tail -n 50 huge.csv
```
