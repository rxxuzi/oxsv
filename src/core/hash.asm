; SPDX-License-Identifier: MIT

%include "platform.inc"

%define HASH_ENTRY_SIZE	32

section .bss

align 8
ht_ptr:		resq 1
ht_cap:		resq 1
ht_count:	resq 1

section .text

; hash_fnv1a(ptr, len) → rax
global hash_fnv1a
hash_fnv1a:
	mov	rax, 0xcbf29ce484222325
	mov	r8, 0x100000001b3
	test	rsi, rsi
	jz	.done
	xor	ecx, ecx
.loop:
	movzx	edx, byte [rdi + rcx]
	xor	rax, rdx
	imul	rax, r8
	inc	ecx
	cmp	rcx, rsi
	jb	.loop
.done:
	ret

; hash_init(capacity) → eax 0/-1
global hash_init
hash_init:
	mov	[rel ht_cap], rdi
	mov	qword [rel ht_count], 0
	mov	rsi, rdi
	shl	rsi, 5
	mov	rax, SYS_MMAP
	xor	edi, edi
	mov	edx, PROT_READ | PROT_WRITE
	mov	r10d, MAP_PRIVATE | MAP_ANONYMOUS
	mov	r8d, -1
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.err
	mov	[rel ht_ptr], rax
	xor	eax, eax
	ret
.err:
	mov	eax, -1
	ret

; hash_upsert(key_ptr, key_len) → rax = count after increment
global hash_upsert
hash_upsert:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rdi
	mov	r13, rsi
	call	hash_fnv1a
	mov	r14, rax

	mov	rcx, [rel ht_cap]
	dec	rcx
	and	rax, rcx
	mov	r15, rax
	mov	rbx, [rel ht_ptr]

.probe:
	mov	rdi, r15
	shl	rdi, 5
	add	rdi, rbx

	cmp	qword [rdi], 0
	je	.insert

	cmp	[rdi + 24], r14
	jne	.next
	cmp	[rdi + 8], r13
	jne	.next

	; compare key bytes
	push	rdi
	mov	rdi, [rdi]
	mov	rsi, r12
	mov	rcx, r13
	repe cmpsb
	pop	rdi
	jne	.next

	inc	qword [rdi + 16]
	mov	rax, [rdi + 16]
	jmp	.done

.next:
	inc	r15
	mov	rcx, [rel ht_cap]
	dec	rcx
	and	r15, rcx
	jmp	.probe

.insert:
	mov	[rdi], r12
	mov	[rdi + 8], r13
	mov	qword [rdi + 16], 1
	mov	[rdi + 24], r14
	inc	qword [rel ht_count]

	; check load: count * 4 > cap * 3 → grow
	mov	rax, [rel ht_count]
	shl	rax, 2
	mov	rcx, [rel ht_cap]
	lea	rdx, [rcx + rcx*2]
	cmp	rax, rdx
	jg	.grow
	mov	eax, 1
	jmp	.done

.grow:
	call	hash_grow
	mov	eax, 1

.done:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

; hash_count() → rax
global hash_count
hash_count:
	mov	rax, [rel ht_count]
	ret

; hash_entries() → rax
global hash_entries
hash_entries:
	mov	rax, [rel ht_ptr]
	ret

; hash_capacity() → rax
global hash_capacity
hash_capacity:
	mov	rax, [rel ht_cap]
	ret

; hash_free()
global hash_free
hash_free:
	mov	rdi, [rel ht_ptr]
	mov	rsi, [rel ht_cap]
	shl	rsi, 5
	mov	rax, SYS_MUNMAP
	syscall
	ret

; hash_grow — double table capacity and rehash
global hash_grow
hash_grow:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, [rel ht_ptr]
	mov	r13, [rel ht_cap]
	mov	r14, r13
	shl	r14, 1

	mov	rax, SYS_MMAP
	xor	edi, edi
	mov	rsi, r14
	shl	rsi, 5
	mov	edx, PROT_READ | PROT_WRITE
	mov	r10d, MAP_PRIVATE | MAP_ANONYMOUS
	mov	r8d, -1
	xor	r9d, r9d
	syscall
	test	rax, rax
	js	.gd
	mov	rbx, rax
	mov	r15, r14
	dec	r15

	xor	ecx, ecx
.gl:
	cmp	rcx, r13
	jge	.gf
	mov	rdi, rcx
	shl	rdi, 5
	lea	rdi, [r12 + rdi]
	cmp	qword [rdi], 0
	je	.gs

	mov	rax, [rdi + 24]
	and	rax, r15
	push	rcx
	push	rdi
.gp:
	mov	rsi, rax
	shl	rsi, 5
	add	rsi, rbx
	cmp	qword [rsi], 0
	je	.gc
	inc	rax
	and	rax, r15
	jmp	.gp
.gc:
	pop	rdi
	mov	rax, [rdi]
	mov	[rsi], rax
	mov	rax, [rdi + 8]
	mov	[rsi + 8], rax
	mov	rax, [rdi + 16]
	mov	[rsi + 16], rax
	mov	rax, [rdi + 24]
	mov	[rsi + 24], rax
	pop	rcx
.gs:
	inc	ecx
	jmp	.gl

.gf:
	mov	rdi, r12
	mov	rsi, r13
	shl	rsi, 5
	mov	rax, SYS_MUNMAP
	syscall
	mov	[rel ht_ptr], rbx
	mov	[rel ht_cap], r14

.gd:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
