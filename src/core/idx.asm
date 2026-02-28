; SPDX-License-Identifier: MIT

%include "platform.inc"

section .rodata

idx_magic:	db "OXSV"

section .text

; idx_write(path, offsets, row_count, src_size, src_mtime) → rax=0/-1
; rdi=path, rsi=offsets, rdx=row_count, rcx=src_size, r8=src_mtime
global idx_write
idx_write:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 64
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rsi		; offsets
	mov	r13, rdx		; row_count
	mov	r14, rcx		; src_size
	mov	r15, r8			; src_mtime

	; open(path, O_WRONLY|O_CREAT|O_TRUNC, 0644)
	mov	rax, SYS_OPEN		; 2
	mov	esi, O_WRONLY | O_CREAT | O_TRUNC
	mov	edx, 0644o
	syscall
	test	eax, eax
	js	.werr
	mov	ebx, eax		; fd

	; build header on stack: "OXSV" + version(1) + row_count
	mov	dword [rbp-48], 0x5653584F	; "OXSV" little-endian
	mov	dword [rbp-44], 1		; version
	mov	[rbp-40], r13			; row_count

	; write header (16 bytes)
	mov	rax, SYS_WRITE		; 1
	mov	edi, ebx
	lea	rsi, [rbp-48]
	mov	edx, 16
	syscall
	test	rax, rax
	js	.werr_close

	; write offsets (row_count * 8 bytes)
	mov	rax, SYS_WRITE		; 1
	mov	edi, ebx
	mov	rsi, r12
	mov	rdx, r13
	shl	rdx, 3			; * 8
	syscall
	test	rax, rax
	js	.werr_close

	; build footer: src_size + src_mtime + checksum(0) + reserved(0)
	mov	[rbp-32], r14		; src_size
	mov	[rbp-24], r15		; src_mtime
	mov	qword [rbp-16], 0	; checksum
	mov	qword [rbp-8], 0	; reserved

	; write footer (32 bytes)
	mov	rax, SYS_WRITE		; 1
	mov	edi, ebx
	lea	rsi, [rbp-32]
	mov	edx, 32
	syscall
	test	rax, rax
	js	.werr_close

	; close
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall

	xor	eax, eax
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

.werr_close:
	mov	rax, SYS_CLOSE
	mov	edi, ebx
	syscall
.werr:
	mov	eax, -1
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

; idx_open(path, src_size, src_mtime, map_out, row_count_out) → rax=0/-1
; rdi=path, rsi=src_size, rdx=src_mtime, rcx=map_out, r8=row_count_out
global idx_open
idx_open:
	push	rbp
	mov	rbp, rsp
	sub	rsp, STAT_BUF_SIZE
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rsi		; expected src_size
	mov	r13, rdx		; expected src_mtime
	mov	r14, rcx		; map_out
	mov	r15, r8			; row_count_out

	; open(path, O_RDONLY)
	mov	rax, SYS_OPEN		; 2
	xor	esi, esi
	xor	edx, edx
	syscall
	test	eax, eax
	js	.oerr
	mov	ebx, eax		; fd

	; fstat to get .idx file size
	mov	rax, SYS_FSTAT		; 5
	mov	edi, ebx
	lea	rsi, [rbp - STAT_BUF_SIZE]
	syscall
	test	eax, eax
	js	.oerr_close

	mov	r9, [rbp - STAT_BUF_SIZE + STAT_ST_SIZE]	; idx file size

	; mmap the .idx file
	mov	rax, SYS_MMAP		; 9
	xor	edi, edi
	mov	rsi, r9			; length
	mov	edx, PROT_READ
	mov	r10d, MAP_PRIVATE
	mov	r8d, ebx
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.oerr_close
	mov	r8, rax			; map addr

	; close fd
	push	r8
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	pop	r8

	; validate magic
	cmp	dword [r8], 0x5653584F	; "OXSV"
	jne	.oerr_unmap

	; validate version
	cmp	dword [r8 + 4], 1
	jne	.oerr_unmap

	; get row_count
	mov	rax, [r8 + 8]		; row_count

	; validate total size: 16 + row_count*8 + 32
	mov	rcx, rax
	shl	rcx, 3
	add	rcx, 48			; 16 + 32
	; idx file might be slightly larger, just check minimum
	mov	r9, [rbp - STAT_BUF_SIZE + STAT_ST_SIZE]
	cmp	r9, rcx
	jb	.oerr_unmap

	; validate source_size (footer at 16 + row_count*8)
	mov	rcx, rax
	shl	rcx, 3
	add	rcx, 16
	cmp	[r8 + rcx], r12		; src_size match?
	jne	.oerr_unmap

	; validate source_mtime
	cmp	[r8 + rcx + 8], r13	; src_mtime match?
	jne	.oerr_unmap

	; success
	mov	[r14], r8		; *map_out
	mov	rcx, [r8 + 8]
	mov	[r15], rcx		; *row_count_out

	xor	eax, eax
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

.oerr_unmap:
	; munmap(r8, idx_file_size)
	mov	rdi, r8
	mov	rsi, [rbp - STAT_BUF_SIZE + STAT_ST_SIZE]
	mov	rax, SYS_MUNMAP		; 11
	syscall
	jmp	.oerr

.oerr_close:
	mov	rax, SYS_CLOSE
	mov	edi, ebx
	syscall
.oerr:
	mov	eax, -1
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

; idx_close(map_addr, row_count)
global idx_close
idx_close:
	; size = 16 + row_count*8 + 32
	shl	rsi, 3
	add	rsi, 48
	mov	rax, SYS_MUNMAP		; 11
	syscall
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
