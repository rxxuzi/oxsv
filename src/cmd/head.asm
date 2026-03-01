; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open_lazy
extern mmap_close
extern scan_find_byte
extern num_parse_i64
extern out_init
extern out_write
extern out_flush

section .rodata

err_usage:	db "usage: oxsv head [-n NUM] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_head(int argc, char **argv)
global oxsv_head
oxsv_head:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi		; argc
	mov	r13, rsi		; argv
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
	; -n: next arg is number
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	; parse number - find length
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
	mov	r14d, eax		; N
	jmp	.skip_arg
.set_file:
	mov	r15d, ecx
.skip_arg:
	inc	ecx
	jmp	.parse

.open:
	; find file
	test	r15d, r15d
	jnz	.do_open
	; use last non-flag arg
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
	call	mmap_open_lazy
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.done

	call	out_init

	; output header line + N data rows = N+1 newlines worth (or N if -n)
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	xor	ebx, ebx		; pos = 0
	mov	r12d, r14d		; lines to output = N
	cmp	byte [rel oxsv_no_headers], 0
	jne	.line_loop
	inc	r12d			; +1 for header

.line_loop:
	test	r12d, r12d
	jz	.flush
	cmp	rbx, [rel file_size]
	jge	.flush

	; find next newline
	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, [rel file_size]
	sub	rsi, rbx
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r13, rax		; save newline offset

	; output line including newline
	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, r13
	lea	rdx, [rbx + r13]
	cmp	rdx, [rel file_size]
	jge	.last_line
	inc	rsi			; include newline
.last_line:
	call	out_write

	add	rbx, r13
	cmp	rbx, [rel file_size]
	jge	.flush
	inc	rbx			; skip past newline
	dec	r12d
	jmp	.line_loop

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
