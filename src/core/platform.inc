; SPDX-License-Identifier: MIT

%ifndef PLATFORM_INC
%define PLATFORM_INC

; --- Version ---
%define OXSV_VERSION "1.0.0"

; --- System V AMD64 ABI ---
%define ARG1 rdi
%define ARG2 rsi
%define ARG3 rdx
%define ARG4 rcx
%define ARG5 r8
%define ARG6 r9

; --- Linux Syscall Numbers (x86-64) ---
%define SYS_READ        0
%define SYS_WRITE       1
%define SYS_OPEN        2
%define SYS_CLOSE       3
%define SYS_FSTAT       5
%define SYS_MMAP        9
%define SYS_MUNMAP      11
%define SYS_MADVISE     28
%define SYS_EXIT        60

; --- open() flags ---
%define O_RDONLY        0
%define O_WRONLY        1
%define O_CREAT         0x40
%define O_TRUNC         0x200

; --- mmap constants ---
%define PROT_READ       0x1
%define PROT_WRITE      0x2
%define MAP_PRIVATE     0x02
%define MAP_POPULATE    0x08000
%define MAP_ANONYMOUS   0x20

; --- madvise ---
%define MADV_SEQUENTIAL 2

; --- stat(2) ---
%define SYS_STAT        4
%define STAT_ST_SIZE    48
%define STAT_ST_MTIME   88
%define STAT_BUF_SIZE   144

; --- CSV constants ---
%define NEWLINE         0x0A
%define COMMA           0x2C
%define QUOTE           0x22
%define CR              0x0D

; --- I/O ---
%define STDOUT          1
%define STDERR          2
%define OUT_BUF_SIZE    65536

; --- Utility macros ---
%macro prologue 1
	push	rbp
	mov	rbp, rsp
	sub	rsp, %1
%endmacro

%macro epilogue 0
	leave
	ret
%endmacro

%endif
