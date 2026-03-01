VERSION_MAJOR = 1
VERSION_MINOR = 0
VERSION_PATCH = 0
VERSION       = $(VERSION_MAJOR).$(VERSION_MINOR).$(VERSION_PATCH)

NASM      = nasm
NASMFLAGS = -f elf64 -g -F dwarf -I./src/core/
CC        = gcc
CFLAGS    = -Wall -Wextra -std=c99 -O2 -I./include
LDFLAGS   =

SRC_DIR   = src
OUT_DIR   = out
OBJ_DIR   = $(OUT_DIR)/obj

C_SRC     = $(SRC_DIR)/main.c
ASM_ROOT  = $(SRC_DIR)/oxsv.asm
ASM_CMD   = $(wildcard $(SRC_DIR)/cmd/*.asm)
ASM_CORE  = $(wildcard $(SRC_DIR)/core/*.asm)

ASM_OBJ   = $(OBJ_DIR)/oxsv.o
ASM_OBJ  += $(ASM_CMD:$(SRC_DIR)/cmd/%.asm=$(OBJ_DIR)/cmd_%.o)
ASM_OBJ  += $(ASM_CORE:$(SRC_DIR)/core/%.asm=$(OBJ_DIR)/core_%.o)
OBJ        = $(OBJ_DIR)/main.o $(ASM_OBJ)

TARGET = $(OUT_DIR)/oxsv

all: $(TARGET)

$(OBJ_DIR):
	@mkdir -p $(OBJ_DIR)

$(TARGET): $(OBJ_DIR) $(OBJ)
	@echo "  LINK  $@"
	@$(CC) $(OBJ) -o $@ $(LDFLAGS)
	@echo "  Done: $@"

$(OBJ_DIR)/main.o: $(SRC_DIR)/main.c include/oxsv.h | $(OBJ_DIR)
	@echo "  CC    $<"
	@$(CC) $(CFLAGS) -c $< -o $@

$(OBJ_DIR)/oxsv.o: $(SRC_DIR)/oxsv.asm $(SRC_DIR)/core/platform.inc | $(OBJ_DIR)
	@echo "  NASM  $<"
	@$(NASM) $(NASMFLAGS) $< -o $@

$(OBJ_DIR)/cmd_%.o: $(SRC_DIR)/cmd/%.asm $(SRC_DIR)/core/platform.inc | $(OBJ_DIR)
	@echo "  NASM  $<"
	@$(NASM) $(NASMFLAGS) $< -o $@

$(OBJ_DIR)/core_%.o: $(SRC_DIR)/core/%.asm $(SRC_DIR)/core/platform.inc | $(OBJ_DIR)
	@echo "  NASM  $<"
	@$(NASM) $(NASMFLAGS) $< -o $@

debug: CFLAGS    = -Wall -Wextra -std=c99 -g -O0 -DDEBUG -I./include
debug: NASMFLAGS = -f elf64 -g -F dwarf -I./src/core/ -DDEBUG
debug: clean all

release: CFLAGS    = -Wall -Wextra -std=c99 -O2 -DNDEBUG -I./include
release: NASMFLAGS = -f elf64 -O2 -I./src/core/
release: LDFLAGS   = -s
release: clean all

test: all
	@echo "=== Running tests ==="
	@failed=0; passed=0; \
	for t in test/test_*.sh; do \
		if bash "$$t"; then \
			passed=$$((passed + 1)); \
		else \
			failed=$$((failed + 1)); \
		fi; \
	done; \
	echo ""; \
	echo "$$passed passed, $$failed failed"; \
	[ $$failed -eq 0 ]

test-compat: all
	@bash test/test_xsv_compat.sh

BENCH_OBJ = $(filter-out $(OBJ_DIR)/main.o, $(OBJ))

bench: all
	@echo "  CC    test/bench.c"
	@$(CC) -O2 -Wall -I./include -o test/bench test/bench.c $(BENCH_OBJ)
	@echo ""
	@./test/bench

bench-xsv: all
	@bash test/bench.sh

size: all
	@echo "=== Binary size ==="
	@ls -lh $(TARGET)
	@size $(TARGET)
	@echo ""
	@echo "=== Per-object ==="
	@for f in $(OBJ); do printf "  %6d  %s\n" $$(stat -c%s "$$f") "$$f"; done

install: release
	install -m 755 $(TARGET) /usr/local/bin/oxsv

clean:
	@echo "  CLEAN"
	@rm -rf $(OUT_DIR)

.PHONY: all debug release test test-compat bench bench-xsv size install clean
