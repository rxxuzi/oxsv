; SPDX-License-Identifier: MIT

%include "platform.inc"

section .text

; sort_rows(array, count, mode)
; rdi=array of 32-byte descriptors [offset, key_ptr, key_len, row_len]
; rsi=count, edx=mode (bit0: 0=lex 1=numeric)
; Heapsort in-place. Ascending order.
global sort_rows
sort_rows:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14

	mov	r12, rdi
	mov	r13, rsi
	mov	r14d, edx

	cmp	r13, 2
	jl	.done

	; build max-heap
	mov	rbx, r13
	shr	rbx, 1
	dec	rbx
.build:
	cmp	rbx, 0
	jl	.extract
	mov	rdi, rbx
	mov	rsi, r13
	call	.sift_down
	dec	rbx
	jmp	.build

.extract:
	mov	rbx, r13
	dec	rbx
.ext_loop:
	cmp	rbx, 0
	jle	.done
	xor	edi, edi
	mov	rsi, rbx
	call	.swap
	xor	edi, edi
	mov	rsi, rbx
	call	.sift_down
	dec	rbx
	jmp	.ext_loop

.done:
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

; .sift_down(root, heap_size)
.sift_down:
	push	r15
	mov	r15, rdi
.sd_loop:
	lea	rax, [r15 * 2 + 1]
	cmp	rax, rsi
	jge	.sd_done

	; check right child
	lea	rdx, [rax + 1]
	cmp	rdx, rsi
	jge	.sd_got_largest
	push	rsi
	push	rax
	mov	rdi, rax
	mov	rsi, rdx
	call	.compare_at
	pop	rax
	pop	rsi
	mov	rcx, rax
	jge	.sd_got_largest
	inc	rcx
	jmp	.sd_cmp_root
.sd_got_largest:
	mov	rcx, rax
.sd_cmp_root:
	push	rsi
	push	rcx
	mov	rdi, r15
	mov	rsi, rcx
	call	.compare_at
	pop	rcx
	pop	rsi
	jge	.sd_done

	push	rsi
	push	rcx
	mov	rdi, r15
	mov	rsi, rcx
	call	.swap
	pop	rcx
	pop	rsi
	mov	r15, rcx
	jmp	.sd_loop
.sd_done:
	pop	r15
	ret

; .compare_at(idx_a, idx_b) → flags
.compare_at:
	push	rbx
	mov	rax, rdi
	shl	rax, 5
	lea	r8, [r12 + rax]
	mov	rax, rsi
	shl	rax, 5
	lea	r9, [r12 + rax]

	test	r14d, 1
	jnz	.cmp_num

	; lexicographic: cmpsb does [rsi]-[rdi], so rsi=a, rdi=b for a-b
	mov	rsi, [r8 + 8]
	mov	rdi, [r9 + 8]
	mov	rcx, [r8 + 16]
	mov	rbx, rcx
	mov	rdx, [r9 + 16]
	cmp	rcx, rdx
	cmova	rcx, rdx
	test	rcx, rcx
	jz	.cmp_len
	repe cmpsb
	jne	.cmp_set
.cmp_len:
	cmp	rbx, [r9 + 16]
.cmp_set:
	pop	rbx
	ret

.cmp_num:
	mov	rax, [r8 + 8]
	cmp	rax, [r9 + 8]
	pop	rbx
	ret

; .swap(idx_a, idx_b)
.swap:
	mov	rax, rdi
	shl	rax, 5
	add	rax, r12
	mov	rcx, rsi
	shl	rcx, 5
	add	rcx, r12
	; swap 32 bytes
	mov	rdi, [rax]
	mov	rsi, [rcx]
	mov	[rax], rsi
	mov	[rcx], rdi
	mov	rdi, [rax + 8]
	mov	rsi, [rcx + 8]
	mov	[rax + 8], rsi
	mov	[rcx + 8], rdi
	mov	rdi, [rax + 16]
	mov	rsi, [rcx + 16]
	mov	[rax + 16], rsi
	mov	[rcx + 16], rdi
	mov	rdi, [rax + 24]
	mov	rsi, [rcx + 24]
	mov	[rax + 24], rsi
	mov	[rcx + 24], rdi
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
