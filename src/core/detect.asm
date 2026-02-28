; SPDX-License-Identifier: MIT

%include "platform.inc"

section .data

detect_done:	db 0

section .bss

; cached CPUID feature flags
global detect_has_avx2
global detect_has_popcnt
global detect_has_bmi1
detect_has_avx2:	resb 1
detect_has_popcnt:	resb 1
detect_has_bmi1:	resb 1

section .text

; void detect_init(void) -- call once at startup
global detect_init
detect_init:
	cmp	byte [rel detect_done], 1
	je	.done
	push	rbx

	; check POPCNT: CPUID(1).ECX bit 23
	mov	eax, 1
	xor	ecx, ecx
	cpuid
	test	ecx, (1 << 23)
	setnz	al
	mov	[rel detect_has_popcnt], al

	; check AVX2 + BMI1: CPUID(7,0).EBX
	mov	eax, 7
	xor	ecx, ecx
	cpuid
	test	ebx, (1 << 5)		; AVX2
	setnz	al
	mov	[rel detect_has_avx2], al
	test	ebx, (1 << 3)		; BMI1
	setnz	al
	mov	[rel detect_has_bmi1], al

	pop	rbx
	mov	byte [rel detect_done], 1
.done:
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
