; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern num_parse_i64
extern out_init
extern out_write
extern out_flush

section .rodata

err_usage:	db "usage: oxsv tail [-n NUM] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_tail(int argc, char **argv)
global oxsv_tail
oxsv_tail:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi
	mov	r13, rsi
	mov	r14d, 10		; default N = 10
	xor	r15d, r15d		; file arg index

	call	oxsv_init

	; parse args
	xor	ecx, ecx
.parse:
	cmp	ecx, r12d
	jge	.open
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.set_file
	cmp	byte [rdi+1], 'n'
	jne	.skip_arg
	cmp	byte [rdi+2], 0
	jne	.skip_arg
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	push	rcx
	xor	esi, esi
.numlen:
	cmp	byte [rdi + rsi], 0
	je	.numlen_done
	inc	esi
	jmp	.numlen
.numlen_done:
	call	num_parse_i64
	pop	rcx
	test	edx, edx
	jnz	.usage
	mov	r14d, eax
	jmp	.skip_arg
.set_file:
	mov	r15d, ecx
.skip_arg:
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
	mov	r12, rax		; offset of first newline
	inc	r12			; header_end = past newline

	; output header line (unless -n)
	cmp	byte [rel oxsv_no_headers], 0
	jne	.skip_header
	mov	rdi, [rel file_addr]
	mov	rsi, r12
	call	out_write
.skip_header:

	; when -n, data starts at byte 0; otherwise past header
	cmp	byte [rel oxsv_no_headers], 0
	je	.data_start_ok
	xor	r12d, r12d		; data starts at 0
.data_start_ok:

	; backward scan from EOF to find start of last N rows
	mov	rbx, [rel file_size]
	dec	rbx			; last byte index

	; skip trailing newline
	mov	rdi, [rel file_addr]
	cmp	byte [rdi + rbx], NEWLINE
	jne	.no_skip_trail
	dec	rbx
.no_skip_trail:

	xor	ecx, ecx		; newline count
.backward:
	cmp	rbx, r12		; don't go before data start
	jl	.backward_done
	cmp	byte [rdi + rbx], NEWLINE
	jne	.backward_next
	inc	ecx
	cmp	ecx, r14d		; found N newlines?
	jge	.backward_found
.backward_next:
	dec	rbx
	jmp	.backward

.backward_found:
	inc	rbx			; start of the line after this newline
	jmp	.output_data

.backward_done:
	; reached header boundary, output all data
	mov	rbx, r12

.output_data:
	; output file[rbx..file_size)
	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, [rel file_size]
	sub	rsi, rbx
	test	rsi, rsi
	jz	.flush
	call	out_write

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

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 32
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
