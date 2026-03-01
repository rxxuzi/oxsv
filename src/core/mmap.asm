; SPDX-License-Identifier: MIT

%include "platform.inc"

section .bss

align 8
stat_buf:	resb 144

section .text

; int mmap_open(const char *path, void **addr_out, size_t *size_out)
; Opens file read-only, mmaps it, returns fd (>=0) or negative errno.
global mmap_open
mmap_open:
	push	rbx
	push	r12
	push	r13
	mov	r12, rsi		; addr_out
	mov	r13, rdx		; size_out

	; open(path, O_RDONLY)
	mov	rax, SYS_OPEN		; 2
	xor	esi, esi		; O_RDONLY
	xor	edx, edx
	syscall
	test	eax, eax
	js	.err
	mov	ebx, eax		; fd

	; fstat(fd, &stat_buf)
	mov	rax, SYS_FSTAT		; 5
	mov	edi, ebx
	lea	rsi, [rel stat_buf]
	syscall
	test	eax, eax
	js	.err_close

	mov	rcx, [rel stat_buf + STAT_ST_SIZE]
	mov	[r13], rcx		; *size_out = st_size

	; handle empty file
	test	rcx, rcx
	jz	.empty

	; mmap(NULL, size, PROT_READ, MAP_PRIVATE|MAP_POPULATE, fd, 0)
	mov	rax, SYS_MMAP		; 9
	xor	edi, edi		; addr = NULL
	mov	rsi, rcx		; length
	mov	edx, PROT_READ
	mov	r10d, MAP_PRIVATE | MAP_POPULATE
	mov	r8d, ebx		; fd
	xor	r9d, r9d		; offset = 0
	syscall
	test	rax, rax
	js	.err_close

	; madvise(addr, size, MADV_SEQUENTIAL)
	push	rax
	mov	rdi, rax
	mov	rsi, [r13]
	mov	edx, MADV_SEQUENTIAL
	mov	rax, SYS_MADVISE	; 28
	syscall
	pop	rax

	mov	[r12], rax		; *addr_out = mapped address

	; close fd (mmap keeps the mapping)
	push	rax
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	pop	rax

	xor	eax, eax		; return 0 success
	pop	r13
	pop	r12
	pop	rbx
	ret

.empty:
	mov	qword [r12], 0		; *addr_out = NULL
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	xor	eax, eax		; return 0 success (empty file)
	pop	r13
	pop	r12
	pop	rbx
	ret

.err_close:
	push	rax
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	pop	rax
.err:
	pop	r13
	pop	r12
	pop	rbx
	ret				; rax < 0

; int mmap_open_lazy(const char *path, void **addr_out, size_t *size_out)
; Like mmap_open but without MAP_POPULATE/madvise — for partial-read commands
global mmap_open_lazy
mmap_open_lazy:
	push	rbx
	push	r12
	push	r13
	mov	r12, rsi
	mov	r13, rdx

	mov	rax, SYS_OPEN		; 2
	xor	esi, esi
	xor	edx, edx
	syscall
	test	eax, eax
	js	.err
	mov	ebx, eax

	mov	rax, SYS_FSTAT		; 5
	mov	edi, ebx
	lea	rsi, [rel stat_buf]
	syscall
	test	eax, eax
	js	.err_close

	mov	rcx, [rel stat_buf + STAT_ST_SIZE]
	mov	[r13], rcx

	test	rcx, rcx
	jz	.empty

	; mmap without MAP_POPULATE — pages fault on access
	mov	rax, SYS_MMAP		; 9
	xor	edi, edi
	mov	rsi, rcx
	mov	edx, PROT_READ
	mov	r10d, MAP_PRIVATE
	mov	r8d, ebx
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.err_close

	mov	[r12], rax

	push	rax
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	pop	rax

	xor	eax, eax
	pop	r13
	pop	r12
	pop	rbx
	ret

.empty:
	mov	qword [r12], 0
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	xor	eax, eax
	pop	r13
	pop	r12
	pop	rbx
	ret

.err_close:
	push	rax
	mov	rax, SYS_CLOSE		; 3
	mov	edi, ebx
	syscall
	pop	rax
.err:
	pop	r13
	pop	r12
	pop	rbx
	ret

; void mmap_close(void *addr, size_t size)
global mmap_close
mmap_close:
	test	rdi, rdi
	jz	.skip
	mov	rax, SYS_MUNMAP		; 11
	syscall
.skip:
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
