; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_out_fd

section .bss

align 16
out_buf:	resb OUT_BUF_SIZE
out_pos:	resq 1

section .text

; void out_init(void)
global out_init
out_init:
	mov	qword [rel out_pos], 0
	ret

; void out_flush(void) -- flush buffer to stdout
global out_flush
out_flush:
	mov	rdx, [rel out_pos]
	test	rdx, rdx
	jz	.done
	mov	rax, SYS_WRITE		; 1
	mov	edi, [rel oxsv_out_fd]
	lea	rsi, [rel out_buf]
	syscall
	mov	qword [rel out_pos], 0
.done:
	ret

; void out_write(const void *buf, size_t len)
global out_write
out_write:
	push	rbx
	push	r12
	push	r13
	mov	r12, rdi		; src buf
	mov	r13, rsi		; len
	xor	ebx, ebx		; bytes written

.loop:
	mov	rcx, r13
	sub	rcx, rbx		; remaining
	jz	.done

	mov	rax, [rel out_pos]
	mov	rdx, OUT_BUF_SIZE
	sub	rdx, rax		; space in buffer
	jz	.flush

	; copy min(remaining, space)
	cmp	rcx, rdx
	cmova	rcx, rdx

	lea	rdi, [rel out_buf]
	add	rdi, rax
	lea	rsi, [r12 + rbx]
	add	[rel out_pos], rcx
	add	rbx, rcx

	; rep movsb copy
	push	rcx
	rep movsb
	pop	rcx
	jmp	.loop

.flush:
	call	out_flush
	jmp	.loop

.done:
	pop	r13
	pop	r12
	pop	rbx
	ret

; void out_putc(int byte)
global out_putc
out_putc:
	mov	rax, [rel out_pos]
	cmp	rax, OUT_BUF_SIZE
	jb	.store
	push	rdi
	call	out_flush
	pop	rdi
	xor	eax, eax
.store:
	lea	rcx, [rel out_buf]
	mov	[rcx + rax], dil
	inc	rax
	mov	[rel out_pos], rax
	ret

; void out_write_u64(uint64_t value) -- write decimal number to output
global out_write_u64
out_write_u64:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 32
	mov	rax, rdi
	lea	rcx, [rbp - 1]
	mov	byte [rcx], 0
	mov	r8, 10

	test	rax, rax
	jnz	.u64_loop
	dec	rcx
	mov	byte [rcx], '0'
	jmp	.u64_write

.u64_loop:
	test	rax, rax
	jz	.u64_write
	xor	edx, edx
	div	r8
	add	dl, '0'
	dec	rcx
	mov	[rcx], dl
	jmp	.u64_loop

.u64_write:
	mov	rdi, rcx
	lea	rsi, [rbp - 1]
	sub	rsi, rcx
	call	out_write
	leave
	ret

; void out_write_i64(int64_t value) -- write signed decimal to output
global out_write_i64
out_write_i64:
	test	rdi, rdi
	jns	out_write_u64
	push	rdi
	mov	dil, '-'
	call	out_putc
	pop	rdi
	neg	rdi
	jmp	out_write_u64

section .note.GNU-stack noalloc noexec nowrite progbits
