; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_delimiter
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern parse_get_field
extern parse_find_column
extern num_parse_i64
extern out_init
extern out_write
extern out_putc
extern out_flush

%define MAX_COLS 64

section .rodata

err_usage:	db "usage: oxsv select <cols> <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0
err_col:	db "error: column not found", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_select(int argc, char **argv)
global oxsv_select
oxsv_select:
	push	rbp
	mov	rbp, rsp
	sub	rsp, MAX_COLS * 4 + 16	; col_indices[MAX_COLS] + locals
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi		; argc
	mov	r13, rsi		; argv

	call	oxsv_init

	cmp	r12d, 2
	jl	.usage

	; argv[0] = column spec, last arg = file
	mov	r14, [r13]		; column spec string
	mov	ecx, r12d
	dec	ecx
	mov	r15, [r13 + rcx*8]	; file path

	; open file
	mov	rdi, r15
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.done

	call	out_init

	; find header end
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; header_len (offset of first \n)

	; strip CR from header
	mov	rbx, r12
	mov	rdi, [rel file_addr]
	test	rbx, rbx
	jz	.hdr_ready
	cmp	byte [rdi + rbx - 1], CR
	jne	.hdr_ready
	dec	rbx			; header line length without CR
.hdr_ready:

	; parse column spec: check if numeric
	cmp	byte [r14], '0'
	jb	.parse_names
	cmp	byte [r14], '9'
	ja	.parse_names

	; --- numeric column indices ---
	xor	ecx, ecx		; num_cols = 0
	mov	rdi, r14
.num_loop:
	cmp	byte [rdi], 0
	je	.cols_ready
	; find comma or end
	mov	rsi, rdi
.num_scan:
	cmp	byte [rsi], 0
	je	.num_parse
	cmp	byte [rsi], ','
	je	.num_parse
	inc	rsi
	jmp	.num_scan
.num_parse:
	; string [rdi, rsi)
	push	rcx
	push	rsi
	mov	rsi, rsi		; save end
	sub	rsi, rdi		; len
	call	num_parse_i64
	pop	rsi
	pop	rcx
	test	edx, edx
	jnz	.usage
	dec	eax			; 1-based → 0-based
	mov	[rbp - MAX_COLS*4 - 16 + rcx*4], eax
	inc	ecx
	cmp	byte [rsi], ','
	jne	.cols_ready
	lea	rdi, [rsi + 1]
	jmp	.num_loop

	; --- name-based column spec ---
.parse_names:
	xor	ecx, ecx		; num_cols = 0
	mov	rdi, r14
.name_loop:
	cmp	byte [rdi], 0
	je	.cols_ready
	mov	rsi, rdi
.name_scan:
	cmp	byte [rsi], 0
	je	.name_resolve
	cmp	byte [rsi], ','
	je	.name_resolve
	inc	rsi
	jmp	.name_scan
.name_resolve:
	push	rcx
	push	rsi
	push	rdi
	; parse_find_column(header_ptr, header_len, name_ptr, name_len)
	mov	rcx, rsi
	sub	rcx, rdi		; name_len
	mov	rdx, rdi		; name_ptr
	mov	rdi, [rel file_addr]	; header_ptr
	mov	rsi, rbx		; header_len
	call	parse_find_column
	pop	rdi
	pop	rsi
	pop	rcx
	cmp	eax, -1
	je	.err_col
	mov	[rbp - MAX_COLS*4 - 16 + rcx*4], eax
	inc	ecx
	cmp	byte [rsi], ','
	jne	.cols_ready
	lea	rdi, [rsi + 1]
	jmp	.name_loop

.cols_ready:
	; ecx = num_cols, indices at [rbp - MAX_COLS*4 - 16]
	mov	[rbp - 8], ecx		; save num_cols
	mov	r13d, ecx

	; output selected header fields (unless -n)
	cmp	byte [rel oxsv_no_headers], 0
	jne	.skip_header
	mov	rdi, [rel file_addr]
	mov	rsi, rbx		; header line len (no CR)
	call	.output_selected_fields
	mov	dil, NEWLINE
	call	out_putc

.skip_header:
	; iterate data rows
	; when -n, data starts at byte 0; otherwise past header
	cmp	byte [rel oxsv_no_headers], 0
	jne	.data_from_zero
	mov	r15, r12
	inc	r15			; data start = past first \n
	jmp	.row_loop
.data_from_zero:
	xor	r15d, r15d
.row_loop:
	cmp	r15, [rel file_size]
	jge	.flush

	; find end of this line
	mov	rdi, [rel file_addr]
	add	rdi, r15
	mov	rsi, [rel file_size]
	sub	rsi, r15
	mov	dl, NEWLINE
	call	scan_find_byte
	mov	r12, rax		; offset to newline (or remaining)

	; line length
	mov	rbx, r12
	; strip CR
	mov	rdi, [rel file_addr]
	add	rdi, r15
	test	rbx, rbx
	jz	.row_next
	cmp	byte [rdi + rbx - 1], CR
	jne	.no_cr
	dec	rbx
.no_cr:
	; output selected fields from this line
	mov	rdi, [rel file_addr]
	add	rdi, r15
	mov	rsi, rbx
	call	.output_selected_fields
	mov	dil, NEWLINE
	call	out_putc

.row_next:
	add	r15, r12
	inc	r15			; skip newline
	jmp	.row_loop

.flush:
	call	out_flush
.done:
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

; helper: output selected fields from line at [rdi, rdi+rsi)
; uses r13d = num_cols, column indices at [rbp - MAX_COLS*4 - 16]
.output_selected_fields:
	push	rbx
	push	r14
	push	r15
	mov	r14, rdi		; line_ptr
	mov	r15, rsi		; line_len
	xor	ebx, ebx		; col counter

.osf_loop:
	cmp	ebx, r13d
	jge	.osf_done

	; output delimiter separator
	test	ebx, ebx
	jz	.osf_get
	push	rbx
	movzx	edi, byte [rel oxsv_delimiter]
	call	out_putc
	pop	rbx

.osf_get:
	mov	rdi, r14
	mov	rsi, r15
	mov	edx, [rbp - MAX_COLS*4 - 16 + rbx*4]
	push	rbx
	call	parse_get_field
	pop	rbx
	; rax = field_ptr, rdx = field_len
	test	rax, rax
	jz	.osf_next
	mov	rdi, rax
	mov	rsi, rdx
	push	rbx
	call	out_write
	pop	rbx

.osf_next:
	inc	ebx
	jmp	.osf_loop

.osf_done:
	pop	r15
	pop	r14
	pop	rbx
	ret

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
	mov	edx, 32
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

.err_col:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_col]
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

section .note.GNU-stack noalloc noexec nowrite progbits
