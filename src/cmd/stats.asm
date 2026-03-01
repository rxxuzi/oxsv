; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern parse_get_field
extern parse_find_column
extern parse_count_fields
extern num_parse_i64
extern out_init
extern out_write
extern out_putc
extern out_flush
extern out_write_u64
extern out_write_i64

%define ACCUM_SIZE	48
%define MAX_COLS	64

section .rodata

err_usage:	db "usage: oxsv stats [-s COL] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0
s_field:	db "field"
s_field_l	equ $ - s_field
s_type:		db "type"
s_type_l	equ $ - s_type
s_min:		db "min"
s_min_l		equ $ - s_min
s_max:		db "max"
s_max_l		equ $ - s_max
s_mean:		db "mean"
s_mean_l	equ $ - s_mean
s_count:	db "count"
s_count_l	equ $ - s_count
s_null:		db "nullcount"
s_null_l	equ $ - s_null
s_int:		db "Integer"
s_int_l		equ $ - s_int
s_uni:		db "Unicode"
s_uni_l		equ $ - s_uni
s_dash:		db "--"
s_dash_l	equ $ - s_dash

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_stats(int argc, char **argv)
global oxsv_stats
oxsv_stats:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 48
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi
	mov	r13, rsi
	call	oxsv_init

	; [rbp-8]=start_col [rbp-16]=hdr_len [rbp-24]=col_name_ptr
	; [rbp-32]=col_name_len [rbp-40]=inner col counter
	mov	qword [rbp-8], 0
	mov	qword [rbp-24], 0
	xor	r15d, r15d		; file arg idx

	; parse args
	xor	ecx, ecx
.parse:
	cmp	ecx, r12d
	jge	.open
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.set_file
	cmp	byte [rdi+1], 's'
	jne	.skip
	cmp	byte [rdi+2], 0
	jne	.skip
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rax, [r13 + rcx*8]
	mov	[rbp-24], rax
	jmp	.skip
.set_file:
	mov	r15d, ecx
.skip:
	inc	ecx
	jmp	.parse

.open:
	test	r15d, r15d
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
	mov	r15d, ecx
.do_open:
	mov	rdi, [r13 + r15*8]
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
	mov	r12, rax
	mov	[rbp-16], rax		; header line len

	; strip CR from header
	mov	r14, r12
	mov	rdi, [rel file_addr]
	test	r14, r14
	jz	.hdr_ready
	cmp	byte [rdi + r14 - 1], CR
	jne	.hdr_ready
	dec	r14
.hdr_ready:
	; count fields
	mov	rdi, [rel file_addr]
	mov	rsi, r14
	call	parse_count_fields
	mov	r13d, eax		; num_cols

	; resolve -s column if specified
	cmp	qword [rbp-24], 0
	je	.alloc
	; strlen of column name
	mov	rdi, [rbp-24]
	xor	ecx, ecx
.slen:
	cmp	byte [rdi + rcx], 0
	je	.slen_done
	inc	ecx
	jmp	.slen
.slen_done:
	mov	[rbp-32], rcx
	mov	rdi, [rel file_addr]
	mov	rsi, r14
	mov	rdx, [rbp-24]
	mov	rcx, [rbp-32]
	call	parse_find_column
	cmp	eax, -1
	je	.usage
	mov	[rbp-8], rax		; start_col = resolved index
	lea	r13d, [eax + 1]		; end_col = start + 1

.alloc:
	; allocate accumulators: num_cols * ACCUM_SIZE (if all) or 1 * ACCUM_SIZE
	mov	eax, r13d
	sub	eax, [rbp-8]		; count = end - start
	imul	eax, ACCUM_SIZE
	mov	rsi, rax
	mov	rax, SYS_MMAP
	xor	edi, edi
	mov	edx, PROT_READ | PROT_WRITE
	mov	r10d, MAP_PRIVATE | MAP_ANONYMOUS
	mov	r8d, -1
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.done
	mov	rbx, rax		; accumulator base

	; init min/max
	mov	eax, r13d
	sub	eax, [rbp-8]
	xor	ecx, ecx
	mov	rdi, 0x7FFFFFFFFFFFFFFF
	mov	rsi, 0x8000000000000000
.init:
	cmp	ecx, eax
	jge	.scan
	imul	edx, ecx, ACCUM_SIZE
	mov	[rbx + rdx], rdi	; min = INT64_MAX
	mov	[rbx + rdx + 8], rsi	; max = INT64_MIN
	inc	ecx
	jmp	.init

.scan:
	; r14 = current file position (after header, or 0 if -n)
	cmp	byte [rel oxsv_no_headers], 0
	jne	.scan_from_zero
	mov	r14, [rbp-16]
	inc	r14
	jmp	.row_loop
.scan_from_zero:
	xor	r14d, r14d

.row_loop:
	cmp	r14, [rel file_size]
	jge	.output
	; find newline
	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, [rel file_size]
	sub	rsi, r14
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; newline offset
	; line_len with CR strip
	mov	r15, r12
	mov	rdi, [rel file_addr]
	add	rdi, r14
	test	r15, r15
	jz	.advance
	cmp	byte [rdi + r15 - 1], CR
	jne	.col_start
	dec	r15

.col_start:
	mov	eax, [rbp-8]		; start_col
	mov	[rbp-40], eax

.col_loop:
	mov	ecx, [rbp-40]
	cmp	ecx, r13d
	jge	.advance

	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, r15
	mov	edx, ecx
	call	parse_get_field

	test	rax, rax
	jz	.null_f
	test	rdx, rdx
	jz	.null_f

	; try parse as integer
	mov	rdi, rax
	mov	rsi, rdx
	call	num_parse_i64

	mov	ecx, [rbp-40]
	sub	ecx, [rbp-8]
	imul	ecx, ACCUM_SIZE

	test	edx, edx
	jnz	.uni_f

	; integer: update min/max/sum/count
	cmp	rax, [rbx + rcx]
	jge	.no_min
	mov	[rbx + rcx], rax
.no_min:
	cmp	rax, [rbx + rcx + 8]
	jle	.no_max
	mov	[rbx + rcx + 8], rax
.no_max:
	add	[rbx + rcx + 16], rax
	inc	qword [rbx + rcx + 24]
	cmp	qword [rbx + rcx + 40], 2
	je	.next_col
	mov	qword [rbx + rcx + 40], 1
	jmp	.next_col

.null_f:
	mov	ecx, [rbp-40]
	sub	ecx, [rbp-8]
	imul	ecx, ACCUM_SIZE
	inc	qword [rbx + rcx + 32]
	jmp	.next_col

.uni_f:
	inc	qword [rbx + rcx + 24]
	mov	qword [rbx + rcx + 40], 2
.next_col:
	inc	dword [rbp-40]
	jmp	.col_loop

.advance:
	add	r14, r12
	inc	r14
	jmp	.row_loop

.output:
	; output header: field\ttype\tmin\tmax\tmean\tcount\tnullcount
	lea	rdi, [rel s_field]
	mov	esi, s_field_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_type]
	mov	esi, s_type_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_min]
	mov	esi, s_min_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_max]
	mov	esi, s_max_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_mean]
	mov	esi, s_mean_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_count]
	mov	esi, s_count_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_null]
	mov	esi, s_null_l
	call	out_write
	mov	dil, NEWLINE
	call	out_putc

	; output per-column stats
	mov	eax, [rbp-8]
	mov	[rbp-40], eax		; col counter
.out_loop:
	mov	ecx, [rbp-40]
	cmp	ecx, r13d
	jge	.flush

	; field name: from header, or numeric index if -n
	cmp	byte [rel oxsv_no_headers], 0
	jne	.out_num_name
	mov	rdi, [rel file_addr]
	mov	rsi, [rbp-16]
	mov	rdi, [rel file_addr]
	mov	edx, ecx
	push	rcx
	call	parse_get_field
	pop	rcx
	test	rax, rax
	jz	.out_skip
	push	rcx
	mov	rdi, rax
	mov	rsi, rdx
	call	out_write
	pop	rcx
	jmp	.out_type
.out_num_name:
	push	rcx
	lea	edi, [ecx + 1]		; 1-based index
	call	out_write_u64
	pop	rcx
.out_type:

	sub	ecx, [rbp-8]
	imul	ecx, ACCUM_SIZE

	; \ttype
	push	rcx
	mov	dil, 9
	call	out_putc
	pop	rcx
	cmp	qword [rbx + rcx + 40], 1
	jne	.out_uni
	push	rcx
	lea	rdi, [rel s_int]
	mov	esi, s_int_l
	call	out_write
	pop	rcx

	; \tmin\tmax\tmean
	push	rcx
	mov	dil, 9
	call	out_putc
	pop	rcx
	push	rcx
	mov	rdi, [rbx + rcx]
	call	out_write_i64
	pop	rcx
	push	rcx
	mov	dil, 9
	call	out_putc
	pop	rcx
	push	rcx
	mov	rdi, [rbx + rcx + 8]
	call	out_write_i64
	pop	rcx
	push	rcx
	mov	dil, 9
	call	out_putc
	pop	rcx
	; mean = sum / count
	push	rcx
	mov	rax, [rbx + rcx + 16]
	cqo
	mov	r8, [rbx + rcx + 24]
	test	r8, r8
	jz	.mean_zero
	idiv	r8
	mov	rdi, rax
	call	out_write_i64
	jmp	.mean_done
.mean_zero:
	lea	rdi, [rel s_dash]
	mov	esi, s_dash_l
	call	out_write
.mean_done:
	pop	rcx
	jmp	.out_counts

.out_uni:
	push	rcx
	lea	rdi, [rel s_uni]
	mov	esi, s_uni_l
	call	out_write
	pop	rcx
	; \t--\t--\t--
	mov	edx, 3
.dash_loop:
	test	edx, edx
	jz	.out_counts
	push	rcx
	push	rdx
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_dash]
	mov	esi, s_dash_l
	call	out_write
	pop	rdx
	pop	rcx
	dec	edx
	jmp	.dash_loop

.out_counts:
	push	rcx
	mov	dil, 9
	call	out_putc
	pop	rcx
	push	rcx
	mov	rdi, [rbx + rcx + 24]
	call	out_write_u64
	pop	rcx
	push	rcx
	mov	dil, 9
	call	out_putc
	pop	rcx
	push	rcx
	mov	rdi, [rbx + rcx + 32]
	call	out_write_u64
	pop	rcx
	push	rcx
	mov	dil, NEWLINE
	call	out_putc
	pop	rcx
.out_skip:
	inc	dword [rbp-40]
	jmp	.out_loop

.flush:
	call	out_flush
	; free accumulators
	mov	rdi, rbx
	mov	eax, r13d
	sub	eax, [rbp-8]
	imul	eax, ACCUM_SIZE
	mov	rsi, rax
	mov	rax, SYS_MUNMAP
	syscall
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

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 34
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
