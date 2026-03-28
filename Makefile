# AppleSiliconAccelerometer Makefile
# 解决 sudo 运行后 .build 权限问题

UID := $(shell id -u)
GID := $(shell id -g)
BIN  := .build/debug

.PHONY: all build test clean \
        dashboard basic orientation streaming filters all-sensors

all: build

build:
	swift build

test:
	swift test

clean:
	rm -rf .build

# ---- Examples (build as current user, run with sudo, fix ownership after) ----

define RUN
	swift build --target $(1) && \
	sudo $(BIN)/$(1); \
	sudo chown -R $(UID):$(GID) .build
endef

dashboard:
	$(call RUN,accel-dashboard)

basic:
	$(call RUN,accel-basic)

orientation:
	$(call RUN,accel-orientation)

streaming:
	$(call RUN,accel-streaming)

filters:
	$(call RUN,accel-filters)

all-sensors:
	$(call RUN,accel-all-sensors)
