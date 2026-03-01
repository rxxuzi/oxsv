; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_delimiter
extern mmap_open_lazy
extern mmap_close
extern scan_find_byte
extern out_init
extern out_write
extern out_write_u64
extern out_putc
extern out_flush

section .rodata

err_usage:	db "usage: oxsv headers <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0
err_empty:	db "error: empty file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_headers(int argc, char **argv)
global oxsv_headers
oxsv_headers:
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

	; find file argument
	xor	ecx, ecx
.find_file:
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.got_file
	inc	ecx
	jmp	.find_file

.got_file:
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open_lazy
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.err_empty

	call	out_init

	; find first newline
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r15, rax		; header line length

	; strip CR
	test	r15, r15
	jz	.parse_done
	mov	rdi, [rel file_addr]
	cmp	byte [rdi + r15 - 1], CR
	jne	.no_cr
	dec	r15
.no_cr:
	; walk header: output "N\tfield\n" for each field
	mov	r12, [rel file_addr]
	xor	ebx, ebx		; field start offset
	mov	r13d, 1			; field number

.field_loop:
	cmp	rbx, r15
	jge	.parse_done

	lea	rdi, [r12 + rbx]
	mov	rsi, r15
	sub	rsi, rbx
	movzx	edx, byte [rel oxsv_delimiter]
	call	scan_find_byte
	mov	r14, rax

	mov	rdi, r13
	call	out_write_u64

	mov	dil, 0x09
	call	out_putc

	lea	rdi, [r12 + rbx]
	mov	rsi, r14
	call	out_write

	mov	dil, NEWLINE
	call	out_putc

	add	rbx, r14
	inc	rbx
	inc	r13d
	jmp	.field_loop

.parse_done:
	call	out_flush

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
	mov	edx, 26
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

.err_empty:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_empty]
	mov	edx, 19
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
