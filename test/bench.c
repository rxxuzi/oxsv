// SPDX-License-Identifier: MIT
/*
 * bench.c -- hot-path microbenchmarks: ASM (SIMD) vs C reference
 *
 * Measures oxsv's core ASM functions against naive C equivalents.
 * Build:  gcc -O2 -Wall -I./include -o test/bench test/bench.c out/obj/*.o
 */

#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>

/* ASM functions under test */
extern void   detect_init(void);
extern size_t scan_count_byte(const void *buf, size_t len, int byte);
extern size_t scan_find_byte(const void *buf, size_t len, int byte);
extern void   parse_get_field(const char *line, size_t len, int idx);

/* oxsv_init sets defaults including delimiter */
extern void   oxsv_init(void);

#define BENCH_ITERS	500

static double ns_elapsed(struct timespec *start, struct timespec *end)
{
	return (end->tv_sec - start->tv_sec) * 1e9 +
	       (end->tv_nsec - start->tv_nsec);
}

static void escape(void *p)
{
	__asm__ volatile("" : : "g"(p) : "memory");
}

static void clobber(void)
{
	__asm__ volatile("" : : : "memory");
}

/* ---- C reference implementations ---- */

static size_t c_count_byte(const uint8_t *buf, size_t len, uint8_t b)
{
	size_t count = 0;

	for (size_t i = 0; i < len; i++) {
		if (buf[i] == b)
			count++;
	}
	return count;
}

static size_t c_find_byte(const uint8_t *buf, size_t len, uint8_t b)
{
	for (size_t i = 0; i < len; i++) {
		if (buf[i] == b)
			return i;
	}
	return len;
}

/* naive CSV field extraction: walk commas */
static const char *c_get_field(const char *line, size_t len, int idx,
			       size_t *out_len)
{
	const char *end = line + len;
	const char *p = line;
	int field = 0;

	while (field < idx && p < end) {
		if (*p == ',')
			field++;
		p++;
	}
	if (field < idx) {
		*out_len = 0;
		return NULL;
	}

	const char *start = p;

	while (p < end && *p != ',')
		p++;

	*out_len = (size_t)(p - start);
	return start;
}

/* ---- benchmarks ---- */

static void bench_count_byte(void)
{
	size_t size = 16 * 1024 * 1024; /* 16 MB */
	uint8_t *buf = malloc(size);
	struct timespec t0, t1;
	double asm_ns, c_ns;
	volatile size_t result = 0;

	/* fill with mixed data, ~6% newlines */
	for (size_t i = 0; i < size; i++)
		buf[i] = (uint8_t)((i * 7 + 13) & 0xFF);

	escape(buf);

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < BENCH_ITERS; i++) {
		result = scan_count_byte(buf, size, 0x0A);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	asm_ns = ns_elapsed(&t0, &t1) / BENCH_ITERS;

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < BENCH_ITERS; i++) {
		result = c_count_byte(buf, size, 0x0A);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	c_ns = ns_elapsed(&t0, &t1) / BENCH_ITERS;

	printf("  scan_count_byte (16MB, 0x0A):\n");
	printf("    ASM (SIMD):   %8.0f us  (%.1f GB/s)\n",
	       asm_ns / 1000, (size / (asm_ns / 1e9)) / 1e9);
	printf("    C (loop):     %8.0f us  (%.1f GB/s)\n",
	       c_ns / 1000, (size / (c_ns / 1e9)) / 1e9);
	printf("    speedup:      %.1fx\n", c_ns / asm_ns);

	(void)result;
	free(buf);
}

static void bench_find_byte(void)
{
	size_t size = 16 * 1024 * 1024;
	uint8_t *buf = malloc(size);
	struct timespec t0, t1;
	double asm_ns, c_ns;
	volatile size_t result = 0;

	/* target near end to force full scan */
	memset(buf, 0x42, size);
	buf[size - 64] = 0x0A;
	escape(buf);

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < BENCH_ITERS; i++) {
		result = scan_find_byte(buf, size, 0x0A);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	asm_ns = ns_elapsed(&t0, &t1) / BENCH_ITERS;

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < BENCH_ITERS; i++) {
		result = c_find_byte(buf, size, 0x0A);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	c_ns = ns_elapsed(&t0, &t1) / BENCH_ITERS;

	printf("  scan_find_byte (16MB, near-end):\n");
	printf("    ASM (SIMD):   %8.0f us  (%.1f GB/s)\n",
	       asm_ns / 1000, (size / (asm_ns / 1e9)) / 1e9);
	printf("    C (loop):     %8.0f us  (%.1f GB/s)\n",
	       c_ns / 1000, (size / (c_ns / 1e9)) / 1e9);
	printf("    speedup:      %.1fx\n", c_ns / asm_ns);

	(void)result;
	free(buf);
}

static void bench_find_byte_early(void)
{
	size_t size = 16 * 1024 * 1024;
	uint8_t *buf = malloc(size);
	struct timespec t0, t1;
	double asm_ns, c_ns;
	volatile size_t result = 0;

	/* target at offset 200 — typical CSV line length */
	memset(buf, 0x42, size);
	buf[200] = 0x0A;
	escape(buf);

	int iters = BENCH_ITERS * 100; /* cheap op, need more iters */

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < iters; i++) {
		result = scan_find_byte(buf, size, 0x0A);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	asm_ns = ns_elapsed(&t0, &t1) / iters;

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < iters; i++) {
		result = c_find_byte(buf, size, 0x0A);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	c_ns = ns_elapsed(&t0, &t1) / iters;

	printf("  scan_find_byte (hit at offset 200):\n");
	printf("    ASM (SIMD):   %8.0f ns\n", asm_ns);
	printf("    C (loop):     %8.0f ns\n", c_ns);
	printf("    speedup:      %.1fx\n", c_ns / asm_ns);

	(void)result;
	free(buf);
}

static void bench_get_field(void)
{
	/* typical CSV line */
	const char *line = "12345,alice,alice1234@kernel.org,C,OpenBSD,vim,MIT,compiler,active,42,1500,300,35.123456,-120.654321,systems;crypto,2024-01-15,minimal implementation";
	size_t len = strlen(line);
	int iters = BENCH_ITERS * 200;
	struct timespec t0, t1;
	double asm_ns, c_ns;

	/* extract field 9 (status = "active") */
	volatile size_t dummy = 0;

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < iters; i++) {
		parse_get_field(line, len, 9);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	asm_ns = ns_elapsed(&t0, &t1) / iters;

	size_t flen;

	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (int i = 0; i < iters; i++) {
		c_get_field(line, len, 9, &flen);
		clobber();
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	c_ns = ns_elapsed(&t0, &t1) / iters;

	printf("  parse_get_field (field 9/18, 160B line):\n");
	printf("    ASM:          %8.0f ns\n", asm_ns);
	printf("    C:            %8.0f ns\n", c_ns);
	printf("    speedup:      %.1fx\n", c_ns / asm_ns);

	(void)dummy;
	(void)flen;
}

int main(void)
{
	oxsv_init();

	printf("\n=== oxsv hot-path benchmark ===\n");
	printf("  (scan tests: %d iterations, field tests: %dx)\n\n",
	       BENCH_ITERS, BENCH_ITERS * 200);

	bench_count_byte();
	printf("\n");
	bench_find_byte();
	printf("\n");
	bench_find_byte_early();
	printf("\n");
	bench_get_field();

	printf("\n=== done ===\n\n");
	return 0;
}
