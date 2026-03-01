; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_delimiter
extern mmap_open
extern mmap_close
extern scan_find_byte
extern out_init
extern out_write
extern out_putc
extern out_flush

section .rodata

err_usage:	db "usage: oxsv fmt [-t] [--out-delimiter CHAR] <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_fmt(int argc, char **argv)
global oxsv_fmt
oxsv_fmt:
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

	; r14b = output delimiter (default: tab)
	mov	r14b, 9
	xor	r15d, r15d

	xor	ecx, ecx
.parse:
	cmp	ecx, r12d
	jge	.open
	mov	rdi, [r13 + rcx*8]
	cmp	byte [rdi], '-'
	jne	.set_file
	cmp	byte [rdi+1], 't'
	jne	.check_delim
	cmp	byte [rdi+2], 0
	jne	.check_delim
	mov	r14b, 9
	jmp	.skip
.check_delim:
	cmp	byte [rdi+1], '-'
	jne	.skip
	; check "--out-delimiter"
	cmp	dword [rdi+2], 0x2D74756F	; "out-"
	jne	.skip
	inc	ecx
	cmp	ecx, r12d
	jge	.usage
	mov	rdi, [r13 + rcx*8]
	mov	r14b, [rdi]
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
	jz	.close
	call	out_init

	; scan file, replace commas with output delimiter
	xor	ebx, ebx
.scan:
	mov	rcx, [rel file_size]
	sub	rcx, rbx
	jle	.done

	push	rbx
	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, rcx
	movzx	edx, byte [rel oxsv_delimiter]
	call	scan_find_byte
	pop	rbx
	mov	r15, rax

	; write segment before comma
	test	r15, r15
	jz	.put_delim
	push	rbx
	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, r15
	call	out_write
	pop	rbx

.put_delim:
	add	rbx, r15
	cmp	rbx, [rel file_size]
	jge	.done
	push	rbx
	mov	dil, r14b
	call	out_putc
	pop	rbx
	inc	rbx
	jmp	.scan

.done:
	call	out_flush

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
	pop	rbp
	ret

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 52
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
