; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_delimiter

section .text

; parse_get_field(line_ptr, line_len, field_idx) → rax=field_ptr, rdx=field_len
; Extract 0-based field from CSV line. Returns NULL/0 if field_idx out of range.
global parse_get_field
parse_get_field:
	push	rbx
	mov	r8, rdi			; line_ptr
	mov	r9, rsi			; line_len
	mov	ecx, edx		; target field_idx
	movzx	r11d, byte [rel oxsv_delimiter]

	lea	r10, [r8 + r9]		; end ptr

	; skip to field_idx-th field
	xor	ebx, ebx		; current field index
	cmp	ebx, ecx
	je	.found_start

.skip_field:
	cmp	r8, r10
	jge	.not_found
	cmp	byte [r8], r11b
	je	.next_field
	inc	r8
	jmp	.skip_field

.next_field:
	inc	r8			; skip delimiter
	inc	ebx
	cmp	ebx, ecx
	jne	.skip_field

.found_start:
	mov	rax, r8			; field start
	; find end of field
.find_end:
	cmp	r8, r10
	jge	.at_end
	cmp	byte [r8], r11b
	je	.at_end
	inc	r8
	jmp	.find_end

.at_end:
	mov	rdx, r8
	sub	rdx, rax		; field_len
	pop	rbx
	ret

.not_found:
	xor	eax, eax
	xor	edx, edx
	pop	rbx
	ret

; parse_find_column(header_ptr, header_len, name_ptr, name_len) → rax=0-based index, -1 if not found
global parse_find_column
parse_find_column:
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rdi		; header_ptr
	mov	r13, rsi		; header_len
	mov	r14, rdx		; name_ptr
	mov	r15, rcx		; name_len
	movzx	r11d, byte [rel oxsv_delimiter]

	xor	ebx, ebx		; field index
	lea	r8, [r12 + r13]		; end ptr
	mov	rdi, r12		; current pos

.col_loop:
	cmp	rdi, r8
	jge	.col_not_found

	; find end of current field
	mov	rsi, rdi		; field start
.col_find_end:
	cmp	rdi, r8
	jge	.col_check
	cmp	byte [rdi], r11b
	je	.col_check
	inc	rdi
	jmp	.col_find_end

.col_check:
	; field is [rsi, rdi), length = rdi - rsi
	mov	rcx, rdi
	sub	rcx, rsi		; field_len
	cmp	rcx, r15		; same length as name?
	jne	.col_next

	; compare bytes
	push	rdi
	push	r11
	mov	rdi, rsi
	mov	rsi, r14
	mov	rcx, r15
	repe cmpsb
	pop	r11
	pop	rdi
	je	.col_found

.col_next:
	; advance past delimiter
	cmp	rdi, r8
	jge	.col_not_found
	inc	rdi			; skip delimiter
	inc	ebx
	jmp	.col_loop

.col_found:
	mov	eax, ebx
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

.col_not_found:
	mov	eax, -1
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

; parse_count_fields(line_ptr, line_len) → rax = number of fields
global parse_count_fields
parse_count_fields:
	mov	rcx, 1			; at least one field
	lea	rdx, [rdi + rsi]
	movzx	r8d, byte [rel oxsv_delimiter]
.pcf_loop:
	cmp	rdi, rdx
	jge	.pcf_done
	cmp	byte [rdi], r8b
	jne	.pcf_skip
	inc	rcx
.pcf_skip:
	inc	rdi
	jmp	.pcf_loop
.pcf_done:
	mov	rax, rcx
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
