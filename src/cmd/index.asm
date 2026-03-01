; SPDX-License-Identifier: MIT

%include "platform.inc"

extern oxsv_init
extern oxsv_no_headers
extern mmap_open
extern mmap_close
extern scan_find_byte
extern scan_count_byte
extern idx_write
extern out_init
extern out_write
extern out_flush

section .rodata

err_usage:	db "usage: oxsv index <file>", NEWLINE, 0
err_open:	db "error: cannot open file", NEWLINE, 0
err_alloc:	db "error: memory allocation failed", NEWLINE, 0
err_write:	db "error: cannot write index", NEWLINE, 0
msg_done:	db "index created", NEWLINE, 0

section .bss

align 8
file_addr:	resq 1
file_size:	resq 1

section .text

; int oxsv_index(int argc, char **argv)
global oxsv_index
oxsv_index:
	push	rbp
	mov	rbp, rsp
	sub	rsp, STAT_BUF_SIZE + 272	; stat buf + path buf
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12d, edi		; argc
	mov	r13, rsi		; argv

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
	mov	r14, rdi		; save file path

	; open + mmap
	lea	rsi, [rel file_addr]
	lea	rdx, [rel file_size]
	call	mmap_open
	test	eax, eax
	js	.err_open

	mov	rsi, [rel file_size]
	test	rsi, rsi
	jz	.done

	; stat source file for mtime
	mov	rax, SYS_STAT		; 4
	mov	rdi, r14
	lea	rsi, [rbp - STAT_BUF_SIZE]
	syscall
	mov	r15, [rbp - STAT_BUF_SIZE + STAT_ST_MTIME]	; mtime

	; count newlines to get row count
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_count_byte
	mov	r12, rax		; total newline count

	; adjust: if no trailing newline, there's one more line
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	cmp	byte [rdi + rsi - 1], NEWLINE
	je	.no_adj
	inc	r12
.no_adj:
	; data rows = total lines - 1 (header), unless -n
	cmp	byte [rel oxsv_no_headers], 0
	jne	.no_hdr_dec
	dec	r12			; row_count
.no_hdr_dec:
	test	r12, r12
	jz	.done			; no data rows

	; allocate offsets array: row_count * 8
	mov	rax, SYS_MMAP		; 9
	xor	edi, edi
	mov	rsi, r12
	shl	rsi, 3			; row_count * 8
	mov	edx, PROT_READ | PROT_WRITE
	mov	r10d, MAP_PRIVATE | MAP_ANONYMOUS
	mov	r8d, -1
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.err_alloc
	mov	r13, rax		; offsets buffer

	; find data start: skip header unless -n
	cmp	byte [rel oxsv_no_headers], 0
	jne	.idx_from_zero
	mov	rdi, [rel file_addr]
	mov	rsi, [rel file_size]
	mov	dl, NEWLINE
	call	scan_find_byte
	inc	rax			; data start
	mov	rbx, rax		; current pos
	jmp	.idx_record
.idx_from_zero:
	xor	ebx, ebx
.idx_record:

	; record offsets using scan_find_byte loop
	xor	ecx, ecx		; offset index
	mov	[r13], rbx		; offsets[0] = data start
	inc	ecx

.record_loop:
	cmp	rbx, [rel file_size]
	jge	.record_done
	cmp	ecx, r12d
	jge	.record_done

	mov	rdi, [rel file_addr]
	add	rdi, rbx
	mov	rsi, [rel file_size]
	sub	rsi, rbx
	push	rcx
	mov	dl, NEWLINE
	call	scan_find_byte
	pop	rcx
	add	rax, rbx		; absolute position of newline
	lea	rbx, [rax + 1]		; next line start

	cmp	rbx, [rel file_size]
	jge	.record_done
	mov	[r13 + rcx*8], rbx
	inc	ecx
	jmp	.record_loop

.record_done:
	; build .idx path: copy file path + ".idx"
	lea	r8, [rbp - STAT_BUF_SIZE - 260]	; path buffer
	mov	rdi, r14
	mov	rsi, r8
	; copy path
	xor	ecx, ecx
.copy_path:
	mov	al, [rdi + rcx]
	mov	[rsi + rcx], al
	test	al, al
	jz	.append_ext
	inc	ecx
	cmp	ecx, 250
	jge	.append_ext
	jmp	.copy_path
.append_ext:
	mov	dword [rsi + rcx], 0x7864692E	; ".idx" little-endian
	mov	byte [rsi + rcx + 4], 0

	; idx_write(path, offsets, row_count, src_size, src_mtime)
	lea	rdi, [rbp - STAT_BUF_SIZE - 260]
	mov	rsi, r13		; offsets
	mov	rdx, r12		; row_count
	mov	rcx, [rel file_size]	; src_size
	mov	r8, r15			; src_mtime
	call	idx_write
	test	eax, eax
	js	.err_write

	; free offsets buffer
	mov	rdi, r13
	mov	rsi, r12
	shl	rsi, 3
	mov	rax, SYS_MUNMAP		; 11
	syscall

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

.usage:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_usage]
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

.err_alloc:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_alloc]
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

.err_write:
	mov	rax, SYS_WRITE
	mov	edi, STDERR
	lea	rsi, [rel err_write]
	mov	edx, 28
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
