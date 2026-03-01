; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern out_init
extern out_write
extern out_putc
extern out_flush

section .rodata

err_usage:	db "usage: oxsv cat <file1> [file2] ...", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_cat(int argc, char **argv)
global oxsv_cat
oxsv_cat:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi
	mov	r13, rsi
	call	oxsv_init

	test	r12d, r12d
	jz	.usage

	call	out_init
	xor	r14d, r14d

.file_loop:
	cmp	r14d, r12d
	jge	.done

	mov	rdi, [r13 + r14*8]
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.next

	test	r14d, r14d
	jz	.output_all
	; with -n, output all for every file
	cmp	byte [rel oxsv_no_headers], 0
	jne	.output_all

	; subsequent files: skip header
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	; rax = newline offset
	cmp	rax, [rel file_size]
	jge	.next
	inc	rax
	mov	rbx, rax

	; ensure newline before appending
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	sub	rsi, rbx
	test	rsi, rsi
	jz	.next
	add	rdi, rbx
	call	out_write
	jmp	.check_nl

.output_all:
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	call	out_write

.check_nl:
	; if file doesn't end with newline, add one
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	cmp	byte [rdi + rsi - 1], NEWLINE
	je	.next
	mov	dil, NEWLINE
	call	out_putc

.next:
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	call	mmap_close
	inc	r14d
	jmp	.file_loop

.done:
	call	out_flush
	xor	eax, eax
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 37
	syscall
	mov	eax, 1
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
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
	pop	rbp
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
