/* SPDX-License-Identifier: MIT */
#include <stdio.h>
#include <string.h>
#include "oxsv.h"

static struct {
	const char *name;
	int (*fn)(int, char **);
} cmds[] = {
	{"count",	oxsv_count},
	{"headers",	oxsv_headers},
	{"head",	oxsv_head},
	{"tail",	oxsv_tail},
	{"select",	oxsv_select},
	{"search",	oxsv_search},
	{"slice",	oxsv_slice},
	{"index",	oxsv_index},
	{"stats",	oxsv_stats},
	{"frequency",	oxsv_frequency},
	{"freq",	oxsv_frequency},
	{"sort",	oxsv_sort},
	{"fmt",		oxsv_fmt},
	{"cat",		oxsv_cat},
	{NULL, NULL}
};

static int usage(void)
{
	fprintf(stderr,
		"oxsv - SIMD-native CSV toolkit\n"
		"\n"
		"Usage: oxsv <command> [options] <file>\n"
		"\n"
		"Commands:\n"
		"  count      Count data rows\n"
		"  headers    Show column names\n"
		"  head       First N rows (default: 10)\n"
		"  tail       Last N rows (default: 10)\n"
		"  select     Extract columns by name or index\n"
		"  search     Filter rows by pattern match\n"
		"  slice      Extract row range\n"
		"  index      Build row offset index\n"
		"  stats      Column statistics\n"
		"  frequency  Value frequency counts (alias: freq)\n"
		"  sort       Sort rows by column\n"
		"  fmt        Reformat delimiter\n"
		"  cat        Concatenate CSV files\n"
		"  help       Show this help message\n"
		"\n"
		"Global flags:\n"
		"  -d CHAR    Field delimiter (default: ,)\n"
		"  -h         Show help\n"
		"  -V         Show version\n");
	return 1;
}

int main(int argc, char **argv)
{
	if (argc < 2)
		return usage();

	if (strcmp(argv[1], "--version") == 0 || strcmp(argv[1], "-V") == 0) {
		puts(oxsv_version());
		return 0;
	}

	if (strcmp(argv[1], "--help") == 0 || strcmp(argv[1], "-h") == 0 ||
	    strcmp(argv[1], "help") == 0)
		return usage();

	for (int i = 0; cmds[i].name; i++) {
		if (strcmp(argv[1], cmds[i].name) == 0)
			return cmds[i].fn(argc - 2, argv + 2);
	}

	fprintf(stderr, "error: unknown command '%s'\n", argv[1]);
	return 1;
}
