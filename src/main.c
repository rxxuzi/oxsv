/* SPDX-License-Identifier: MIT */
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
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
		"Usage: oxsv [global-flags] <command> [options] <file>\n"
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
		"Global flags (before command):\n"
		"  -d CHAR      Field delimiter (default: ,)\n"
		"  -n           No header row\n"
		"  -o FILE      Output to file instead of stdout\n"
		"  --no-mmap    Use streaming read (for pipes/stdin)\n"
		"  -h           Show help\n"
		"  -v           Show version\n");
	return 1;
}

/* strip global flags (not -n) from sub-command argv, return new argc */
static int extract_sub_global_flags(int argc, char **argv)
{
	int w = 0;
	for (int i = 0; i < argc; i++) {
		const char *a = argv[i];
		if (strcmp(a, "-d") == 0) {
			if (++i >= argc) break;
			oxsv_delimiter = (uint8_t)argv[i][0];
			continue;
		}
		if (strcmp(a, "-o") == 0) {
			if (++i >= argc) break;
			int fd = open(argv[i], O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (fd >= 0)
				oxsv_out_fd = (uint32_t)fd;
			continue;
		}
		if (strcmp(a, "--no-mmap") == 0) {
			oxsv_no_mmap = 1;
			continue;
		}
		/* -n is NOT stripped from sub_argv since head/tail use -n NUM */
		argv[w++] = argv[i];
	}
	return w;
}

int main(int argc, char **argv)
{
	if (argc < 2)
		return usage();

	/* init ASM runtime (CPUID, default globals) */
	oxsv_init();

	/* check --version / --help before anything else */
	for (int i = 1; i < argc; i++) {
		if (strcmp(argv[i], "--version") == 0 || strcmp(argv[i], "-v") == 0) {
			printf("%s\n"
			       "Copyright (C) 2026 rxxuzi.\n"
			       "License MIT: <https://opensource.org/licenses/MIT>\n"
			       "This is free software: you are free to change and redistribute it.\n"
			       "There is NO WARRANTY, to the extent permitted by law.\n",
			       oxsv_version());
			return 0;
		}
		if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0 ||
		    strcmp(argv[i], "help") == 0)
			return usage();
	}

	/* scan pre-command args for global flags */
	int cmd_pos = -1;
	for (int i = 1; i < argc; i++) {
		const char *a = argv[i];
		if (strcmp(a, "-d") == 0) {
			if (++i >= argc) {
				fprintf(stderr, "error: -d requires argument\n");
				return 1;
			}
			oxsv_delimiter = (uint8_t)argv[i][0];
			continue;
		}
		if (strcmp(a, "-n") == 0) {
			oxsv_no_headers = 1;
			continue;
		}
		if (strcmp(a, "-o") == 0) {
			if (++i >= argc) {
				fprintf(stderr, "error: -o requires argument\n");
				return 1;
			}
			int fd = open(argv[i], O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (fd < 0) {
				perror("error: cannot open output file");
				return 1;
			}
			oxsv_out_fd = (uint32_t)fd;
			continue;
		}
		if (strcmp(a, "--no-mmap") == 0) {
			oxsv_no_mmap = 1;
			continue;
		}
		if (a[0] == '-')
			continue; /* skip unknown pre-command flags */
		cmd_pos = i;
		break;
	}

	if (cmd_pos < 0)
		return usage();

	/* extract remaining global flags (-d, -o, --no-mmap) from sub_argv
	   NOTE: -n is NOT extracted here to avoid conflict with head/tail -n NUM */
	int sub_argc = argc - cmd_pos - 1;
	char **sub_argv = argv + cmd_pos + 1;
	sub_argc = extract_sub_global_flags(sub_argc, sub_argv);

	/* dispatch */
	const char *cmd_name = argv[cmd_pos];
	for (int i = 0; cmds[i].name; i++) {
		if (strcmp(cmd_name, cmds[i].name) == 0)
			return cmds[i].fn(sub_argc, sub_argv);
	}

	fprintf(stderr, "error: unknown command '%s'\n", cmd_name);
	return 1;
}
