# LC2Click — LiveContainer 顺序动作连点器 dylib
# 在 macOS（装了 Xcode）上直接 make；CI 见 .github/workflows/build.yml。
# 纯 C 匹配核心可在任意主机跑单测：make test 或 bash tests/run_host_tests.sh

MODULE   := LC2Click
BUILD    := build
IOS_MIN  := 14.0
ARCH     := arm64

SDK := $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CC  := xcrun --sdk iphoneos clang

COMMON := -arch $(ARCH) -target $(ARCH)-apple-ios$(IOS_MIN) -isysroot $(SDK) \
          -O2 -g -fvisibility=hidden \
          -Isrc -Isrc/Core -Isrc/Match -Isrc/UI \
          -Wall -Wextra -Wno-unused-parameter -Wno-unused-variable \
          -Wno-unused-function -Wno-deprecated-declarations \
          -Wno-nullability-completeness -Wno-objc-method-access

MFLAGS     := $(COMMON) -fobjc-arc -fmodules
CFLAGS_IOS := $(COMMON)

FRAMEWORKS := -framework UIKit -framework Foundation -framework CoreGraphics \
              -framework QuartzCore -framework IOKit -framework CoreFoundation

M_SRCS := $(shell find src -name '*.m')
C_SRCS := $(shell find src -name '*.c')
M_OBJS := $(patsubst src/%.m,$(BUILD)/obj/%.o,$(M_SRCS))
C_OBJS := $(patsubst src/%.c,$(BUILD)/obj/%.o,$(C_SRCS))
OBJS   := $(M_OBJS) $(C_OBJS)

DYLIB := $(BUILD)/$(MODULE).dylib

.PHONY: all clean test

all: $(DYLIB)

$(DYLIB): $(OBJS)
	@mkdir -p $(BUILD)
	$(CC) $(COMMON) -dynamiclib -install_name @rpath/$(MODULE).dylib \
	    $(OBJS) -o $@ $(FRAMEWORKS)
	@echo "==> built $@"
	@file $@

$(BUILD)/obj/%.o: src/%.m
	@mkdir -p $(dir $@)
	$(CC) $(MFLAGS) -c $< -o $@

$(BUILD)/obj/%.o: src/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS_IOS) -c $< -o $@

test:
	bash tests/run_host_tests.sh

clean:
	rm -rf $(BUILD) build-host
