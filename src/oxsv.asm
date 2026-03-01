; SPDX-License-Identifier: MIT

%include "platform.inc"

extern detect_init

section .rodata

ver_str:	db "oxsv ", OXSV_VERSION, 0

section .data

init_done:	db 0

section .bss

; global config variables set by main.c before command dispatch
global oxsv_delimiter
global oxsv_no_headers
global oxsv_quoted
global oxsv_no_mmap
global oxsv_out_fd

align 4
oxsv_delimiter:	resb 1
oxsv_no_headers:	resb 1
oxsv_quoted:	resb 1
oxsv_no_mmap:	resb 1
oxsv_out_fd:	resd 1

section .text

; const char *oxsv_version(void)
global oxsv_version
oxsv_version:
	lea	rax, [rel ver_str]
	ret

; void oxsv_init(void) -- call once; second+ calls are no-ops
global oxsv_init
oxsv_init:
	cmp	byte [rel init_done], 1
	je	.done
	call	detect_init
	; set defaults
	mov	byte [rel oxsv_delimiter], COMMA
	mov	byte [rel oxsv_no_headers], 0
	mov	byte [rel oxsv_quoted], 0
	mov	byte [rel oxsv_no_mmap], 0
	mov	dword [rel oxsv_out_fd], STDOUT
	mov	byte [rel init_done], 1
.done:
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
