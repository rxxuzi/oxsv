; SPDX-License-Identifier: MIT

%include "platform.inc"

section .text

; int sys_open(const char *path, int flags, int mode)
global sys_open
sys_open:
	mov	rax, SYS_OPEN		; 2
	syscall
	ret

; int sys_close(int fd)
global sys_close
sys_close:
	mov	rax, SYS_CLOSE		; 3
	syscall
	ret

; ssize_t sys_read(int fd, void *buf, size_t count)
global sys_read
sys_read:
	mov	rax, SYS_READ		; 0
	syscall
	ret

; ssize_t sys_write(int fd, const void *buf, size_t count)
global sys_write
sys_write:
	mov	rax, SYS_WRITE		; 1
	syscall
	ret

; int sys_fstat(int fd, struct stat *buf)
global sys_fstat
sys_fstat:
	mov	rax, SYS_FSTAT		; 5
	syscall
	ret

; void sys_exit(int code)
global sys_exit
sys_exit:
	mov	rax, SYS_EXIT		; 60
	syscall

section .note.GNU-stack noalloc noexec nowrite progbits
