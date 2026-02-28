; SPDX-License-Identifier: MIT

%include "platform.inc"

section .text

; num_parse_i64(str_ptr, str_len) → rax=value, rdx=0(ok)/-1(err)
; Parses decimal integer, stops at first non-digit (after optional sign).
global num_parse_i64
num_parse_i64:
	push	rbx

	mov	r8, rdi			; str
	mov	r9, rsi			; len
	xor	eax, eax		; value = 0
	xor	ecx, ecx		; index = 0
	xor	ebx, ebx		; sign = 0 (positive)

	test	r9, r9
	jz	.err

	; check sign
	cmp	byte [r8], '-'
	jne	.check_plus
	mov	ebx, 1
	inc	ecx
	jmp	.parse
.check_plus:
	cmp	byte [r8], '+'
	jne	.parse
	inc	ecx

.parse:
	cmp	ecx, r9d
	jge	.check_digits
	movzx	edx, byte [r8 + rcx]
	sub	edx, '0'
	cmp	edx, 9
	ja	.check_digits		; not a digit, stop
	imul	rax, 10
	add	rax, rdx
	inc	ecx
	jmp	.parse

.check_digits:
	; must have parsed at least one digit
	test	ebx, ebx
	jz	.check_nonempty
	cmp	ecx, 1			; only had sign char
	jle	.err
	jmp	.apply_sign
.check_nonempty:
	test	ecx, ecx
	jz	.err

.apply_sign:
	test	ebx, ebx
	jz	.ok
	neg	rax

.ok:
	xor	edx, edx		; success
	pop	rbx
	ret

.err:
	xor	eax, eax
	mov	edx, -1
	pop	rbx
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
