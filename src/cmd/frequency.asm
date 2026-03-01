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
extern hash_init
extern hash_upsert
extern hash_count
extern hash_entries
extern hash_capacity
extern hash_free
extern out_init
extern out_write
extern out_putc
extern out_flush
extern out_write_u64

section .rodata

err_usage:	db "usage: oxsv frequency -s COL [-l N] [--asc] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0
s_field:	db "field"
s_field_l	equ $ - s_field
s_value:	db "value"
s_value_l	equ $ - s_value
s_count:	db "count"
s_count_l	equ $ - s_count

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_frequency(int argc, char **argv)
global oxsv_frequency
oxsv_frequency:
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

	; [rbp-8]=col_name_ptr [rbp-16]=col_name_len [rbp-24]=limit (-1=all)
	; [rbp-32]=ascending (0=desc,1=asc) [rbp-40]=col_idx [rbp-48]=field_name_ptr/len
	mov	qword [rbp-8], 0
	mov	qword [rbp-24], -1
	mov	dword [rbp-32], 0
	xor	r15d, r15d

	xor	ecx, ecx
.parse:
	cmp	ecx, r12d
	jge	.open
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.set_file
	cmp	byte [rdi+1], 's'
	jne	.check_l
	cmp	byte [rdi+2], 0
	jne	.check_l
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rax, [r13 + rcx*8]
	mov	[rbp-8], rax
	jmp	.skip
.check_l:
	cmp	byte [rdi+1], 'l'
	jne	.check_asc
	cmp	byte [rdi+2], 0
	jne	.check_asc
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	push	rcx
	xor	esi, esi
.ll:
	cmp	byte [rdi + rsi], 0
	je	.lp
	inc	esi
	jmp	.ll
.lp:
	call	num_parse_i64
	pop	rcx
	mov	[rbp-24], rax
	jmp	.skip
.check_asc:
	cmp	dword [rdi], 0x73612D2D	; "--as"
	jne	.skip
	cmp	byte [rdi+4], 'c'
	jne	.skip
	cmp	byte [rdi+5], 0
	jne	.skip
	mov	dword [rbp-32], 1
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
	jz	.done
	call	out_init

	; find header + resolve column
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; header_len

	mov	rbx, r12
	mov	rdi, [rel file_addr]
	test	rbx, rbx
	jz	.hdr_ok
	cmp	byte [rdi + rbx - 1], CR
	jne	.hdr_ok
	dec	rbx
.hdr_ok:
	; strlen of col name
	mov	rdi, [rbp-8]
	xor	ecx, ecx
.sl:
	cmp	byte [rdi + rcx], 0
	je	.sl_done
	inc	ecx
	jmp	.sl
.sl_done:
	mov	[rbp-16], rcx
	mov	rdi, [rel file_addr]
	mov	rsi, rbx
	mov	rdx, [rbp-8]
	mov	rcx, [rbp-16]
	call	parse_find_column
	cmp	eax, -1
	je	.usage
	mov	[rbp-40], eax		; col_idx

	; save field name ptr/len for output
	mov	rdi, [rbp-8]
	mov	[rbp-48], rdi

	; init hash table (capacity 8192)
	mov	edi, 8192
	call	hash_init

	; scan data rows
	mov	r14, r12
	inc	r14

.row_loop:
	cmp	r14, [rel file_size]
	jge	.collect

	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, [rel file_size]
	sub	rsi, r14
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r13, rax		; newline offset

	mov	r15, r13
	mov	rdi, [rel file_addr]
	add	rdi, r14
	test	r15, r15
	jz	.row_advance
	cmp	byte [rdi + r15 - 1], CR
	jne	.get_field
	dec	r15

.get_field:
	mov	rdi, [rel file_addr]
	add	rdi, r14
	mov	rsi, r15
	mov	edx, [rbp-40]
	call	parse_get_field

	test	rax, rax
	jz	.row_advance
	test	rdx, rdx
	jz	.row_advance

	mov	rdi, rax
	mov	rsi, rdx
	call	hash_upsert

.row_advance:
	add	r14, r13
	inc	r14
	jmp	.row_loop

.collect:
	call	hash_count
	mov	r13, rax		; n entries
	test	r13, r13
	jz	.out_hdr

	; allocate pointer array: n * 8
	mov	rax, SYS_MMAP
	xor	edi, edi
	mov	rsi, r13
	shl	rsi, 3
	mov	edx, PROT_READ | PROT_WRITE
	mov	r10d, MAP_PRIVATE | MAP_ANONYMOUS
	mov	r8d, -1
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.out_hdr
	mov	r12, rax		; ptr array

	; fill pointer array from hash entries
	call	hash_entries
	mov	rbx, rax
	call	hash_capacity
	mov	r15, rax
	xor	ecx, ecx		; hash slot
	xor	edx, edx		; ptr array idx
.fill:
	cmp	rcx, r15
	jge	.sort
	mov	rdi, rcx
	shl	rdi, 5
	add	rdi, rbx
	cmp	qword [rdi], 0
	je	.fill_next
	mov	[r12 + rdx*8], rdi
	inc	edx
.fill_next:
	inc	ecx
	jmp	.fill

.sort:
	; selection sort by count (descending or ascending)
	xor	ecx, ecx
.sort_outer:
	lea	eax, [ecx + 1]
	cmp	eax, r13d
	jge	.out_hdr
	mov	edx, ecx		; best_idx
	mov	eax, ecx
	inc	eax
.sort_inner:
	cmp	eax, r13d
	jge	.sort_swap
	mov	rdi, [r12 + rax*8]
	mov	rsi, [r12 + rdx*8]
	mov	rdi, [rdi + 16]
	cmp	dword [rbp-32], 0
	jne	.sort_asc
	cmp	rdi, [rsi + 16]
	jg	.sort_better
	jmp	.sort_inner_next
.sort_asc:
	cmp	rdi, [rsi + 16]
	jl	.sort_better
	jmp	.sort_inner_next
.sort_better:
	mov	edx, eax
.sort_inner_next:
	inc	eax
	jmp	.sort_inner
.sort_swap:
	cmp	edx, ecx
	je	.sort_next
	mov	rdi, [r12 + rcx*8]
	mov	rsi, [r12 + rdx*8]
	mov	[r12 + rcx*8], rsi
	mov	[r12 + rdx*8], rdi
.sort_next:
	inc	ecx
	jmp	.sort_outer

.out_hdr:
	lea	rdi, [rel s_field]
	mov	esi, s_field_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_value]
	mov	esi, s_value_l
	call	out_write
	mov	dil, 9
	call	out_putc
	lea	rdi, [rel s_count]
	mov	esi, s_count_l
	call	out_write
	mov	dil, NEWLINE
	call	out_putc

	; output rows
	xor	ecx, ecx
.out_loop:
	cmp	rcx, r13
	jge	.out_done
	; check limit
	mov	rax, [rbp-24]
	cmp	rax, -1
	je	.out_row
	cmp	rcx, rax
	jge	.out_done
.out_row:
	push	rcx
	; field name
	mov	rdi, [rbp-48]
	mov	rsi, [rbp-16]
	call	out_write
	mov	dil, 9
	call	out_putc
	pop	rcx
	; value
	push	rcx
	mov	rdi, [r12 + rcx*8]
	mov	rsi, [rdi + 8]		; key_len
	mov	rdi, [rdi]		; key_ptr
	call	out_write
	mov	dil, 9
	call	out_putc
	pop	rcx
	; count
	push	rcx
	mov	rdi, [r12 + rcx*8]
	mov	rdi, [rdi + 16]
	call	out_write_u64
	mov	dil, NEWLINE
	call	out_putc
	pop	rcx
	inc	rcx
	jmp	.out_loop

.out_done:
	call	out_flush
	; free pointer array
	test	r13, r13
	jz	.free_hash
	mov	rdi, r12
	mov	rsi, r13
	shl	rsi, 3
	mov	rax, SYS_MUNMAP
	syscall
.free_hash:
	call	hash_free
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
	mov	edx, 51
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
