/* SPDX-License-Identifier: MIT */
#ifndef OXSV_H
#define OXSV_H

#include <stdint.h>

/* call once before setting globals or dispatching commands */
void oxsv_init(void);

/* global config -- set after oxsv_init(), before command dispatch */
extern uint8_t  oxsv_delimiter;   /* field delimiter (default: ',') */
extern uint8_t  oxsv_no_headers;  /* 1 = first row is data, not header */
extern uint8_t  oxsv_quoted;      /* 1 = enable quoted CSV parsing */
extern uint8_t  oxsv_no_mmap;     /* 1 = use streaming read instead of mmap */
extern uint32_t oxsv_out_fd;      /* output fd (default: 1 = stdout) */

/* subcommands */
int oxsv_count(int argc, char **argv);
int oxsv_headers(int argc, char **argv);
int oxsv_head(int argc, char **argv);
int oxsv_tail(int argc, char **argv);
int oxsv_select(int argc, char **argv);
int oxsv_search(int argc, char **argv);
int oxsv_slice(int argc, char **argv);
int oxsv_index(int argc, char **argv);
int oxsv_stats(int argc, char **argv);
int oxsv_frequency(int argc, char **argv);
int oxsv_sort(int argc, char **argv);
int oxsv_fmt(int argc, char **argv);
int oxsv_cat(int argc, char **argv);

const char *oxsv_version(void);

#endif
