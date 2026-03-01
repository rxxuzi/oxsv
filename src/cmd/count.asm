; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_count_byte
extern out_init
extern out_write_u64
extern out_putc
extern out_flush

section .rodata

err_usage:	db "usage: oxsv count [-n] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_count(int argc, char **argv)
global oxsv_count
oxsv_count:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14

	mov	r12d, edi		; argc
	mov	r13, rsi		; argv

	call	oxsv_init

	; parse args: look for -n flag and file path
	xor	ebx, ebx		; file arg index
	xor	ecx, ecx
.parse_args:
	cmp	ecx, r12d
	jge	.check_file
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.got_file
	cmp	byte [rdi+1], 'n'
	jne	.next_arg
	cmp	byte [rdi+2], 0
	jne	.next_arg
	; local -n sets global no_headers
	mov	byte [rel oxsv_no_headers], 1
	jmp	.next_arg
.got_file:
	mov	ebx, ecx
.next_arg:
	inc	ecx
	jmp	.parse_args

.check_file:
	mov	rdi, [r13 + rbx*8]
	cmp	byte [rdi], '-'
	jne	.do_open
	mov	ecx, r12d
	dec	ecx
.find_file:
	cmp	ecx, 0
	jl	.usage
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.do_open
	dec	ecx
	jmp	.find_file

.do_open:
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.empty_file

	; scan_count_byte(addr, size, NEWLINE)
	mov	rdi, [rel file_addr]
	mov	dl, NEWLINE
	call	scan_count_byte
	mov	rbx, rax

	; if last byte is not newline, add 1 for final line
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	cmp	byte [rdi + rsi - 1], NEWLINE
	je	.no_adjust
	inc	rbx
.no_adjust:
	; subtract header row unless no_headers
	cmp	byte [rel oxsv_no_headers], 0
	jne	.output
	test	rbx, rbx
	jz	.output
	dec	rbx

.output:
	call	out_init
	mov	rdi, rbx
	call	out_write_u64
	mov	dil, NEWLINE
	call	out_putc
	call	out_flush

	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	call	mmap_close

	xor	eax, eax
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

.empty_file:
	call	out_init
	mov	dil, '0'
	call	out_putc
	mov	dil, NEWLINE
	call	out_putc
	call	out_flush
	xor	eax, eax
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
	mov	edx, 29
	syscall
	mov	eax, 1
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
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
