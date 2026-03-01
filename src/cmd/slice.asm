; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern num_parse_i64
extern idx_open
extern idx_close
extern out_init
extern out_write
extern out_flush

section .rodata

err_usage:	db "usage: oxsv slice -i START [-l LEN] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1
idx_map:	resq 1
idx_rows:	resq 1

section .text

; int oxsv_slice(int argc, char **argv)
global oxsv_slice
oxsv_slice:
	push	rbp
	mov	rbp, rsp
	sub	rsp, STAT_BUF_SIZE + 272
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi		; argc
	mov	r13, rsi		; argv

	call	oxsv_init

	; defaults
	mov	r14, -1			; start = -1 (unset)
	mov	r15, -1			; len = -1 (all)
	xor	ebx, ebx		; file arg index

	; parse args
	xor	ecx, ecx
.parse:
	cmp	ecx, r12d
	jge	.open
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.set_file

	; -i: start index
	cmp	byte [rdi+1], 'i'
	jne	.check_l
	cmp	byte [rdi+2], 0
	jne	.check_l
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	push	rcx
	call	.parse_num
	pop	rcx
	mov	r14, rax
	jmp	.next_arg

.check_l:
	; -l: length
	cmp	byte [rdi+1], 'l'
	jne	.next_arg
	cmp	byte [rdi+2], 0
	jne	.next_arg
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	push	rcx
	call	.parse_num
	pop	rcx
	mov	r15, rax
	jmp	.next_arg

.set_file:
	mov	ebx, ecx
.next_arg:
	inc	ecx
	jmp	.parse

.open:
	cmp	r14, -1
	je	.usage

	; find file
	test	ebx, ebx
	jnz	.do_open
	mov	ecx, r12d
	dec	ecx
.find_file:
	cmp	ecx, 0
	jl	.usage
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.found_file
	dec	ecx
	jmp	.find_file
.found_file:
	mov	ebx, ecx
.do_open:
	mov	rdi, [r13 + rbx*8]
	mov	[rbp-8], rdi		; save file path
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.done

	call	out_init

	; find header end
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; header line length
	inc	r12			; include newline

	; output header line (unless -n)
	cmp	byte [rel oxsv_no_headers], 0
	jne	.skip_header
	mov	rdi, [rel file_addr]
	mov	rsi, r12
	call	out_write
	jmp	.try_index
.skip_header:
	; when -n, data starts at byte 0
	xor	r12d, r12d
.try_index:

	; try to load index
	; build .idx path
	lea	r8, [rbp - STAT_BUF_SIZE - 260]
	mov	rdi, [rbp-8]
	mov	rsi, r8
	xor	ecx, ecx
.cp:
	mov	al, [rdi + rcx]
	mov	[rsi + rcx], al
	test	al, al
	jz	.cp_ext
	inc	ecx
	cmp	ecx, 250
	jge	.cp_ext
	jmp	.cp
.cp_ext:
	mov	dword [rsi + rcx], 0x7864692E	; ".idx"
	mov	byte [rsi + rcx + 4], 0

	; stat source for size and mtime
	mov	rax, SYS_STAT		; 4
	mov	rdi, [rbp-8]
	lea	rsi, [rbp - STAT_BUF_SIZE]
	syscall
	test	eax, eax
	js	.stream_path

	mov	rcx, [rbp - STAT_BUF_SIZE + STAT_ST_SIZE]	; src_size
	mov	r8, [rbp - STAT_BUF_SIZE + STAT_ST_MTIME]	; src_mtime

	; idx_open(path, src_size, src_mtime, map_out, row_count_out)
	lea	rdi, [rbp - STAT_BUF_SIZE - 260]
	mov	rsi, rcx
	mov	rdx, r8
	lea	rcx, [rel idx_map]
	lea	r8, [rel idx_rows]
	call	idx_open
	test	eax, eax
	js	.stream_path

	; --- indexed path ---
	mov	r8, [rel idx_map]	; index mmap addr
	mov	r9, [rel idx_rows]	; row count in index

	; clamp start
	cmp	r14, r9
	jge	.idx_done
	; compute end
	mov	rbx, r14
	cmp	r15, -1
	je	.idx_all
	add	rbx, r15
	cmp	rbx, r9
	cmova	rbx, r9
	jmp	.idx_output
.idx_all:
	mov	rbx, r9

.idx_output:
	; offsets are at r8 + 16 + i*8
	; start byte = offsets[r14]
	mov	rdi, r14
	shl	rdi, 3
	add	rdi, 16
	mov	rsi, [r8 + rdi]		; start byte offset

	; end byte = offsets[rbx] or file_size
	cmp	rbx, r9
	jge	.idx_to_eof
	mov	rdi, rbx
	shl	rdi, 3
	add	rdi, 16
	mov	rdx, [r8 + rdi]		; end byte offset
	jmp	.idx_write
.idx_to_eof:
	mov	rdx, [rel file_size]

.idx_write:
	; output [start, end)
	mov	rdi, [rel file_addr]
	add	rdi, rsi
	sub	rdx, rsi
	mov	rsi, rdx
	test	rsi, rsi
	jz	.idx_done
	call	out_write

.idx_done:
	; close index
	mov	rdi, [rel idx_map]
	mov	rsi, [rel idx_rows]
	call	idx_close
	jmp	.flush

	; --- streaming path (no index) ---
.stream_path:
	mov	rbx, r12		; pos = data start (after header)
	xor	ecx, ecx		; row counter

	; skip to row r14
.skip_rows:
	cmp	rcx, r14
	jge	.output_rows
	cmp	rbx, [rel file_size]
	jge	.flush

	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, [rel file_size]
	sub	rsi, rbx
	push	rcx
	mov	dl, NEWLINE
	call	scan_find_byte
	pop	rcx
	add	rbx, rax
	inc	rbx			; skip past newline
	inc	ecx
	jmp	.skip_rows

.output_rows:
	; output r15 rows (or all remaining if r15 == -1)
	xor	ecx, ecx
.out_rows:
	cmp	r15, -1
	je	.out_check
	cmp	rcx, r15
	jge	.flush
.out_check:
	cmp	rbx, [rel file_size]
	jge	.flush

	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, [rel file_size]
	sub	rsi, rbx
	push	rcx
	mov	dl, NEWLINE
	call	scan_find_byte
	pop	rcx

	; output line including newline
	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, rax
	push	rax
	mov	rdx, rbx
	add	rdx, rax
	cmp	rdx, [rel file_size]
	jge	.out_noline
	inc	rsi
.out_noline:
	push	rcx
	call	out_write
	pop	rcx
	pop	rax

	add	rbx, rax
	inc	rbx
	inc	ecx
	jmp	.out_rows

.flush:
	call	out_flush
.done:
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	call	mmap_close

	xor	eax, eax
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

; helper: parse null-terminated decimal number at rdi → rax
.parse_num:
	xor	esi, esi
.pn_len:
	cmp	byte [rdi + rsi], 0
	je	.pn_go
	inc	esi
	jmp	.pn_len
.pn_go:
	call	num_parse_i64
	ret

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 43
	syscall
	mov	eax, 1
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

.err_open:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_open]
	mov	edx, 24
	syscall
	mov	eax, 1
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
