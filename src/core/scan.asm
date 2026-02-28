; SPDX-License-Identifier: MIT

%include "platform.inc"

extern detect_has_avx2
extern detect_has_popcnt

section .text

; size_t scan_count_byte(const void *buf, size_t len, int byte)
; Count occurrences of byte in [buf, buf+len). Returns count in rax.
global scan_count_byte
scan_count_byte:
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rdi		; buf
	mov	r13, rsi		; len
	movzx	r14d, dl		; target byte
	xor	r15d, r15d		; total count

	test	r13, r13
	jz	.return

	cmp	byte [rel detect_has_avx2], 1
	je	.avx2_path
	jmp	.sse2_path

; --- AVX2: 128B unrolled loop ---
.avx2_path:
	vmovd	xmm0, r14d
	vpbroadcastb ymm0, xmm0	; broadcast byte to all 32 lanes

	mov	rdi, r12
	mov	rcx, r13

.avx2_loop128:
	cmp	rcx, 128
	jb	.avx2_loop32

	vpcmpeqb ymm1, ymm0, [rdi]
	vpmovmskb eax, ymm1
	popcnt	eax, eax
	add	r15d, eax

	vpcmpeqb ymm1, ymm0, [rdi + 32]
	vpmovmskb eax, ymm1
	popcnt	eax, eax
	add	r15d, eax

	vpcmpeqb ymm1, ymm0, [rdi + 64]
	vpmovmskb eax, ymm1
	popcnt	eax, eax
	add	r15d, eax

	vpcmpeqb ymm1, ymm0, [rdi + 96]
	vpmovmskb eax, ymm1
	popcnt	eax, eax
	add	r15d, eax

	add	rdi, 128
	sub	rcx, 128
	jmp	.avx2_loop128

.avx2_loop32:
	cmp	rcx, 32
	jb	.avx2_tail
	vpcmpeqb ymm1, ymm0, [rdi]
	vpmovmskb eax, ymm1
	popcnt	eax, eax
	add	r15d, eax
	add	rdi, 32
	sub	rcx, 32
	jmp	.avx2_loop32

.avx2_tail:
	vzeroupper
	jmp	.scalar_tail

; --- SSE2: 64B unrolled loop ---
.sse2_path:
	movd	xmm0, r14d
	punpcklbw xmm0, xmm0
	pshuflw	xmm0, xmm0, 0
	punpcklqdq xmm0, xmm0		; broadcast byte to all 16 lanes

	mov	rdi, r12
	mov	rcx, r13

.sse2_loop64:
	cmp	rcx, 64
	jb	.sse2_loop16

	movdqu	xmm1, [rdi]
	pcmpeqb	xmm1, xmm0
	pmovmskb eax, xmm1
	popcnt	eax, eax
	add	r15d, eax

	movdqu	xmm1, [rdi + 16]
	pcmpeqb	xmm1, xmm0
	pmovmskb eax, xmm1
	popcnt	eax, eax
	add	r15d, eax

	movdqu	xmm1, [rdi + 32]
	pcmpeqb	xmm1, xmm0
	pmovmskb eax, xmm1
	popcnt	eax, eax
	add	r15d, eax

	movdqu	xmm1, [rdi + 48]
	pcmpeqb	xmm1, xmm0
	pmovmskb eax, xmm1
	popcnt	eax, eax
	add	r15d, eax

	add	rdi, 64
	sub	rcx, 64
	jmp	.sse2_loop64

.sse2_loop16:
	cmp	rcx, 16
	jb	.scalar_tail
	movdqu	xmm1, [rdi]
	pcmpeqb	xmm1, xmm0
	pmovmskb eax, xmm1
	popcnt	eax, eax
	add	r15d, eax
	add	rdi, 16
	sub	rcx, 16
	jmp	.sse2_loop16

; --- scalar tail for remaining bytes ---
.scalar_tail:
	test	rcx, rcx
	jz	.return
.byte_loop:
	cmp	byte [rdi], r14b
	sete	al
	movzx	eax, al
	add	r15d, eax
	inc	rdi
	dec	rcx
	jnz	.byte_loop

.return:
	mov	rax, r15
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

; size_t scan_find_byte(const void *buf, size_t len, int byte)
; Find first occurrence of byte. Returns offset or len if not found.
global scan_find_byte
scan_find_byte:
	push	rbx
	push	r12
	push	r13
	push	r14

	mov	r12, rdi		; buf
	mov	r13, rsi		; len
	movzx	r14d, dl		; target byte
	xor	ebx, ebx		; offset

	test	r13, r13
	jz	.find_notfound

	cmp	byte [rel detect_has_avx2], 1
	je	.find_avx2
	jmp	.find_sse2

.find_avx2:
	vmovd	xmm0, r14d
	vpbroadcastb ymm0, xmm0
	mov	rdi, r12
	mov	rcx, r13

.find_avx2_loop:
	cmp	rcx, 32
	jb	.find_scalar
	vpcmpeqb ymm1, ymm0, [rdi]
	vpmovmskb eax, ymm1
	test	eax, eax
	jnz	.find_avx2_hit
	add	rdi, 32
	add	rbx, 32
	sub	rcx, 32
	jmp	.find_avx2_loop

.find_avx2_hit:
	bsf	eax, eax
	add	rbx, rax
	vzeroupper
	jmp	.find_found

.find_sse2:
	movd	xmm0, r14d
	punpcklbw xmm0, xmm0
	pshuflw	xmm0, xmm0, 0
	punpcklqdq xmm0, xmm0
	mov	rdi, r12
	mov	rcx, r13

.find_sse2_loop:
	cmp	rcx, 16
	jb	.find_scalar
	movdqu	xmm1, [rdi]
	pcmpeqb	xmm1, xmm0
	pmovmskb eax, xmm1
	test	eax, eax
	jnz	.find_sse2_hit
	add	rdi, 16
	add	rbx, 16
	sub	rcx, 16
	jmp	.find_sse2_loop

.find_sse2_hit:
	bsf	eax, eax
	add	rbx, rax
	jmp	.find_found

.find_scalar:
	test	rcx, rcx
	jz	.find_notfound
	cmp	byte [rdi], r14b
	je	.find_found
	inc	rdi
	inc	rbx
	dec	rcx
	jmp	.find_scalar

.find_found:
	mov	rax, rbx
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

.find_notfound:
	mov	rax, r13
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
