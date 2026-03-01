; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern parse_get_field
extern parse_find_column
extern num_parse_i64
extern out_init
extern out_write
extern out_putc
extern out_flush

; search modes
%define SEARCH_EXACT	0
%define SEARCH_SUB	1
%define SEARCH_GT	2
%define SEARCH_LT	3
%define SEARCH_GE	4
%define SEARCH_LE	5

section .rodata

err_usage:	db "usage: oxsv search -s COL [--sub|--gt|--lt|--ge|--le] PAT <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_search(int argc, char **argv)
global oxsv_search
oxsv_search:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 64
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi		; argc
	mov	r13, rsi		; argv

	call	oxsv_init

	; parse args: file = last arg
	cmp	r12d, 3
	jl	.usage

	; [rbp-8]  = column name ptr
	; [rbp-16] = pattern ptr
	; [rbp-24] = search mode
	; [rbp-32] = pattern strlen
	; [rbp-40] = column name strlen
	; [rbp-48] = numeric value (for gt/lt/ge/le)
	mov	qword [rbp-8], 0
	mov	qword [rbp-16], 0
	mov	dword [rbp-24], SEARCH_EXACT

	; file is last arg
	mov	ecx, r12d
	dec	ecx
	mov	r15, [r13 + rcx*8]	; file path

	; scan args
	xor	ecx, ecx
.arg_loop:
	mov	eax, r12d
	dec	eax
	cmp	ecx, eax		; skip last (file)
	jge	.args_done
	mov	rdi, [r13 + rcx*8]

	; check -s
	cmp	word [rdi], 0x732D	; "-s"
	jne	.check_flags
	cmp	byte [rdi+2], 0
	jne	.check_flags
	inc	ecx
	mov	rax, [r13 + rcx*8]
	mov	[rbp-8], rax		; column name
	jmp	.arg_next

.check_flags:
	cmp	word [rdi], 0x2D2D	; "--"
	jne	.set_pattern

	; check specific flags
	cmp	dword [rdi], 0x62757325	; won't match, just using cmp chain
	; --gt
	cmp	dword [rdi], 0x74672D2D
	jne	.not_gt
	cmp	byte [rdi+4], 0
	jne	.not_gt
	mov	dword [rbp-24], SEARCH_GT
	jmp	.arg_next
.not_gt:
	; --lt
	cmp	dword [rdi], 0x746C2D2D
	jne	.not_lt
	cmp	byte [rdi+4], 0
	jne	.not_lt
	mov	dword [rbp-24], SEARCH_LT
	jmp	.arg_next
.not_lt:
	; --ge
	cmp	dword [rdi], 0x65672D2D
	jne	.not_ge
	cmp	byte [rdi+4], 0
	jne	.not_ge
	mov	dword [rbp-24], SEARCH_GE
	jmp	.arg_next
.not_ge:
	; --le
	cmp	dword [rdi], 0x656C2D2D
	jne	.not_le
	cmp	byte [rdi+4], 0
	jne	.not_le
	mov	dword [rbp-24], SEARCH_LE
	jmp	.arg_next
.not_le:
	; --sub
	cmp	dword [rdi], 0x75732D2D
	jne	.set_pattern
	cmp	byte [rdi+4], 'b'
	jne	.set_pattern
	cmp	byte [rdi+5], 0
	jne	.set_pattern
	mov	dword [rbp-24], SEARCH_SUB
	jmp	.arg_next

.set_pattern:
	mov	[rbp-16], rdi
.arg_next:
	inc	ecx
	jmp	.arg_loop

.args_done:
	; validate
	cmp	qword [rbp-8], 0
	je	.usage
	cmp	qword [rbp-16], 0
	je	.usage

	; compute strlen of column name and pattern
	mov	rdi, [rbp-8]
	call	.strlen
	mov	[rbp-40], rax
	mov	rdi, [rbp-16]
	call	.strlen
	mov	[rbp-32], rax

	; for numeric modes, parse pattern as i64
	cmp	dword [rbp-24], SEARCH_GT
	jl	.open_file
	mov	rdi, [rbp-16]
	mov	rsi, [rbp-32]
	call	num_parse_i64
	mov	[rbp-48], rax

.open_file:
	mov	rdi, r15
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.done

	call	out_init

	; find header end + resolve column index
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; offset of first newline

	; resolve column
	mov	rbx, r12
	mov	rdi, [rel file_addr]
	cmp	byte [rdi + rbx - 1], CR
	jne	.no_hdr_cr
	dec	rbx
.no_hdr_cr:
	mov	rdi, [rel file_addr]
	mov	rsi, rbx		; header len without CR
	mov	rdx, [rbp-8]		; column name
	mov	rcx, [rbp-40]		; column name len
	call	parse_find_column
	cmp	eax, -1
	je	.usage
	mov	r14d, eax		; target column index

	; output header line (unless -n)
	cmp	byte [rel oxsv_no_headers], 0
	jne	.skip_header
	mov	rdi, [rel file_addr]
	mov	rsi, r12
	inc	rsi			; include newline
	call	out_write
.skip_header:

	; iterate data rows
	mov	r15, r12
	inc	r15			; data start

.row_loop:
	cmp	r15, [rel file_size]
	jge	.flush

	; find line end
	mov	rdi, [rel file_addr]
	add	rdi, r15
	mov	rsi, [rel file_size]
	sub	rsi, r15
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; offset to newline

	; line length, strip CR
	mov	rbx, r12
	mov	rdi, [rel file_addr]
	add	rdi, r15
	test	rbx, rbx
	jz	.next_row
	cmp	byte [rdi + rbx - 1], CR
	jne	.get_field
	dec	rbx
.get_field:
	; extract target field
	mov	rdi, [rel file_addr]
	add	rdi, r15
	mov	rsi, rbx
	mov	edx, r14d
	call	parse_get_field
	; rax = field_ptr, rdx = field_len
	test	rax, rax
	jz	.next_row

	; match based on mode
	mov	ecx, [rbp-24]
	cmp	ecx, SEARCH_EXACT
	je	.match_exact
	cmp	ecx, SEARCH_SUB
	je	.match_sub
	jmp	.match_numeric

.match_exact:
	cmp	rdx, [rbp-32]		; same length?
	jne	.next_row
	mov	rdi, rax
	mov	rsi, [rbp-16]
	mov	rcx, rdx
	repe cmpsb
	jne	.next_row
	jmp	.output_row

.match_sub:
	; find pattern as substring in field
	mov	r8, rax			; field_ptr
	mov	r9, rdx			; field_len
	mov	r10, [rbp-16]		; pattern
	mov	r11, [rbp-32]		; pattern_len
	cmp	r11, r9
	ja	.next_row		; pattern longer than field
	; sliding window
	mov	rcx, r9
	sub	rcx, r11
	inc	rcx			; number of positions to check
	xor	ebx, ebx
.sub_loop:
	cmp	rbx, rcx
	jge	.next_row
	; compare at position rbx
	push	rcx
	push	rbx
	lea	rdi, [r8 + rbx]
	mov	rsi, r10
	mov	rcx, r11
	repe cmpsb
	pop	rbx
	pop	rcx
	je	.output_row
	inc	rbx
	jmp	.sub_loop

.match_numeric:
	; parse field as i64
	mov	rdi, rax
	mov	rsi, rdx
	push	rax
	call	num_parse_i64
	pop	rcx			; discard saved rax
	test	edx, edx
	jnz	.next_row		; skip non-numeric fields
	mov	rbx, rax		; field value
	mov	rcx, [rbp-48]		; comparison value
	mov	edx, [rbp-24]
	cmp	edx, SEARCH_GT
	je	.cmp_gt
	cmp	edx, SEARCH_LT
	je	.cmp_lt
	cmp	edx, SEARCH_GE
	je	.cmp_ge
	; SEARCH_LE
	cmp	rbx, rcx
	jle	.output_row
	jmp	.next_row
.cmp_gt:
	cmp	rbx, rcx
	jg	.output_row
	jmp	.next_row
.cmp_lt:
	cmp	rbx, rcx
	jl	.output_row
	jmp	.next_row
.cmp_ge:
	cmp	rbx, rcx
	jge	.output_row
	jmp	.next_row

.output_row:
	; output entire line including newline
	mov	rdi, [rel file_addr]
	add	rdi, r15
	mov	rsi, r12
	; include newline if present
	mov	rax, r15
	add	rax, r12
	cmp	rax, [rel file_size]
	jge	.out_noline
	inc	rsi
.out_noline:
	call	out_write

.next_row:
	add	r15, r12
	inc	r15
	jmp	.row_loop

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

; helper: strlen(rdi) → rax
.strlen:
	xor	eax, eax
.sl:
	cmp	byte [rdi + rax], 0
	je	.sl_done
	inc	eax
	jmp	.sl
.sl_done:
	ret

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 65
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
