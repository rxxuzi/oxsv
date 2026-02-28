; SPDX-License-Identifier: MIT

%include "platform.inc"

extern detect_init

section .rodata

ver_str:	db "oxsv ", OXSV_VERSION, 0

section .text

; const char *oxsv_version(void)
global oxsv_version
oxsv_version:
	lea	rax, [rel ver_str]
	ret

; void oxsv_init(void) -- call once before any command
global oxsv_init
oxsv_init:
	call	detect_init
	ret

section .note.GNU-stack noalloc noexec nowrite progbits
