/* SPDX-License-Identifier: MIT */
#ifndef OXSV_H
#define OXSV_H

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
