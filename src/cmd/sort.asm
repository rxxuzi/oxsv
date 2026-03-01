; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern scan_count_byte
extern parse_get_field
extern parse_find_column
extern num_parse_i64
extern sort_rows
extern out_init
extern out_write
extern out_putc
extern out_flush

section .rodata

err_usage:	db "usage: oxsv sort -s COL [-N] [-R] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_sort(int argc, char **argv)
global oxsv_sort
oxsv_sort:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 64
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi
	mov	r13, rsi
	call	oxsv_init

	; [rbp-8]=col_name [rbp-16]=mode (bit0:numeric) [rbp-24]=reverse
	; [rbp-32]=desc_array [rbp-40]=header_end [rbp-48]=col_idx
	mov	qword [rbp-8], 0
	mov	dword [rbp-16], 0
	mov	dword [rbp-24], 0
	xor	r15d, r15d

	xor	ecx, ecx
.parse:
	cmp	ecx, r12d
	jge	.open
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.set_file
	cmp	byte [rdi+1], 's'
	jne	.check_N
	cmp	byte [rdi+2], 0
	jne	.check_N
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rax, [r13 + rcx*8]
	mov	[rbp-8], rax
	jmp	.skip
.check_N:
	cmp	byte [rdi+1], 'N'
	jne	.check_R
	cmp	byte [rdi+2], 0
	jne	.check_R
	mov	dword [rbp-16], 1
	jmp	.skip
.check_R:
	cmp	byte [rdi+1], 'R'
	jne	.skip
	cmp	byte [rdi+2], 0
	jne	.skip
	mov	dword [rbp-24], 1
	jmp	.skip
.set_file:
	mov	r15d, ecx
.skip:
	inc	ecx
	jmp	.parse

.open:
	cmp	qword [rbp-8], 0
	je	.usage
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
	jz	.close
	call	out_init

	; find header end
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	[rbp-40], rax

	; resolve column
	mov	rbx, rax
	mov	rdi, [rel file_addr]
	test	rbx, rbx
	jz	.hdr_ok
	cmp	byte [rdi + rbx - 1], CR
	jne	.hdr_ok
	dec	rbx
.hdr_ok:
	mov	rdi, [rbp-8]
	xor	ecx, ecx
.sl:
	cmp	byte [rdi + rcx], 0
	je	.sl_done
	inc	ecx
	jmp	.sl
.sl_done:
	mov	rdi, [rel file_addr]
	mov	rsi, rbx
	mov	rdx, [rbp-8]
	call	parse_find_column
	cmp	eax, -1
	je	.usage
	mov	[rbp-48], eax

	; compute data start
	mov	r14, [rbp-40]
	cmp	r14, [rel file_size]
	jge	.output_hdr
	inc	r14

	; count data rows
	push	r14
	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, [rel file_size]
	sub	rsi, r14
	mov	dl, NEWLINE
	call	scan_count_byte
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	cmp	byte [rdi + rsi - 1], NEWLINE
	je	.cnt_ok
	inc	rax
.cnt_ok:
	pop	r14
	mov	r13, rax
	test	r13, r13
	jz	.output_hdr

	; allocate descriptor array: r13 * 32
	mov	rsi, r13
	shl	rsi, 5
	mov	rax, SYS_MMAP
	xor	edi, edi
	mov	edx, PROT_READ | PROT_WRITE
	mov	r10d, MAP_PRIVATE | MAP_ANONYMOUS
	mov	r8d, -1
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.output_hdr
	mov	[rbp-32], rax
	mov	r12, rax

	; build descriptors
	xor	ebx, ebx
.build:
	cmp	rbx, r13
	jge	.do_sort
	cmp	r14, [rel file_size]
	jge	.adj_count

	push	rbx
	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, [rel file_size]
	sub	rsi, r14
	mov	dl, NEWLINE
	call	scan_find_byte
	pop	rbx
	mov	r15, rax

	; content length without CR
	mov	rcx, r15
	mov	rdi, [rel file_addr]
	add	rdi, r14
	test	rcx, rcx
	jz	.get_key
	cmp	byte [rdi + rcx - 1], CR
	jne	.get_key
	dec	rcx

.get_key:
	push	rbx
	push	rcx
	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, rcx
	mov	edx, [rbp-48]
	call	parse_get_field
	pop	rcx
	pop	rbx

	; fill descriptor
	mov	rdi, rbx
	shl	rdi, 5
	add	rdi, r12
	mov	[rdi], r14
	mov	[rdi + 24], rcx

	test	rax, rax
	jz	.empty_key
	mov	[rdi + 16], rdx

	test	dword [rbp-16], 1
	jz	.key_lex

	push	rdi
	push	rbx
	mov	rdi, rax
	mov	esi, edx
	call	num_parse_i64
	pop	rbx
	pop	rdi
	mov	[rdi + 8], rax
	jmp	.build_next

.key_lex:
	mov	[rdi + 8], rax
	jmp	.build_next

.empty_key:
	mov	qword [rdi + 8], 0
	mov	qword [rdi + 16], 0

.build_next:
	add	r14, r15
	inc	r14
	inc	rbx
	jmp	.build

.adj_count:
	mov	r13, rbx

.do_sort:
	mov	rdi, r12
	mov	rsi, r13
	mov	edx, [rbp-16]
	call	sort_rows

.output_hdr:
	cmp	byte [rel oxsv_no_headers], 0
	jne	.skip_hdr
	mov	rdi, [rel file_addr]
	mov	rsi, [rbp-40]
	cmp	rsi, [rel file_size]
	jge	.hdr_eof
	inc	rsi
.hdr_eof:
	call	out_write
.skip_hdr:

	test	r13, r13
	jz	.flush

	cmp	dword [rbp-24], 0
	jne	.out_rev

	xor	ebx, ebx
.out_fwd:
	cmp	rbx, r13
	jge	.flush
	push	rbx
	mov	rax, rbx
	shl	rax, 5
	add	rax, r12
	mov	rdi, [rel file_addr]
	add	rdi, [rax]
	mov	rsi, [rax + 24]
	call	out_write
	mov	dil, NEWLINE
	call	out_putc
	pop	rbx
	inc	rbx
	jmp	.out_fwd

.out_rev:
	mov	rbx, r13
	dec	rbx
.out_rev_loop:
	cmp	rbx, 0
	jl	.flush
	push	rbx
	mov	rax, rbx
	shl	rax, 5
	add	rax, r12
	mov	rdi, [rel file_addr]
	add	rdi, [rax]
	mov	rsi, [rax + 24]
	call	out_write
	mov	dil, NEWLINE
	call	out_putc
	pop	rbx
	dec	rbx
	jmp	.out_rev_loop

.flush:
	call	out_flush
	test	r13, r13
	jz	.close
	mov	rdi, [rbp-32]
	mov	rsi, r13
	shl	rsi, 5
	mov	rax, SYS_MUNMAP
	syscall

.close:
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
	mov	edx, 42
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
