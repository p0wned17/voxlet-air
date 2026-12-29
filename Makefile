SHELL := /bin/bash
export PATH := $(CURDIR)/.build/rust/bin:$(PATH)
export CARGO_HOME := $(CURDIR)/.build/cargo
export MACOSX_DEPLOYMENT_TARGET := 14.0
TINY := .build/tinyasr
LIB := $(TINY)/target/release/libtinyasr.a
APP := dist/Voxlet Air.app
INSTALL_DIR ?= $(HOME)/Applications
SWIFTC := xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path .build/SwiftCache
SWIFT := $(SWIFTC) -parse-as-library -import-objc-header $(TINY)/include/tinyasr.h
SOURCES := $(sort $(wildcard Sources/*.swift))
CORE := $(filter-out Sources/App.swift,$(SOURCES))
SIGN_ID ?= -

.PHONY: all app run deps test offline-test check fixtures install dmg release showcase
all: app

deps:
	@test "$$(uname -sm)" = "Darwin arm64" || { echo "Voxlet Air requires a Mac with Apple silicon."; exit 1; }
	@command -v cargo >/dev/null || ./scripts/local-rust.sh
	@./scripts/fetch-tinyasr.sh
	@env "PATH=$$PATH" cargo build --manifest-path $(TINY)/Cargo.toml --release --offline --features c-api

$(LIB):
	@$(MAKE) --no-print-directory deps
	@test -s "$@"

.build/VoxletAir: $(SOURCES) $(LIB) Makefile
	$(SWIFT) -O -whole-module-optimization $(SOURCES) $(LIB) -o $@

.build/VoxletAir.icns: scripts/Icon.swift
	@mkdir -p .build/VoxletAir.iconset
	$(SWIFTC) scripts/Icon.swift -o .build/DrawIcon
	.build/DrawIcon .build/VoxletAir.iconset
	iconutil -c icns .build/VoxletAir.iconset -o $@

app: deps
	@$(MAKE) --no-print-directory .build/VoxletAir .build/VoxletAir.icns
	@plutil -lint Resources/Info.plist Resources/*.lproj/*.strings
	@mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources/Models"
	@cp Resources/Info.plist "$(APP)/Contents/"
	@install -m 755 .build/VoxletAir "$(APP)/Contents/MacOS/"
	@cp -R Resources/*.lproj "$(APP)/Contents/Resources/"
	@cp .build/VoxletAir.icns LICENSE NOTICE.md "$(APP)/Contents/Resources/"
	@cp -R Licenses "$(APP)/Contents/Resources/"
	@cp $(TINY)/models/{en-ru-uk.tzf,silero_vad.onnx,tinypar.tpar} "$(APP)/Contents/Resources/Models/"
	codesign --force --sign "$(SIGN_ID)" $(if $(filter -,$(SIGN_ID)),--timestamp=none,--options runtime --timestamp) "$(APP)"
	@codesign --verify --strict "$(APP)"
	@echo "Built $(CURDIR)/$(APP)"

install: app
	@./scripts/install.sh "$(INSTALL_DIR)"

run: app
	@if pgrep -x VoxletAir >/dev/null; then \
		echo "Quit the running copy of Voxlet Air before opening another one."; \
	else open "$(APP)"; fi

fixtures:
	@./scripts/fixtures.sh

.build/Tests: $(CORE) $(wildcard Tests/*.swift) $(LIB) Makefile
	$(SWIFT) -O -warnings-as-errors $(CORE) Tests/*.swift $(LIB) -o $@

test offline-test: app fixtures
	@$(MAKE) --no-print-directory .build/Tests
	$(if $(filter offline-test,$@),/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)') .build/Tests "$(APP)/Contents/Resources/Models"

check: deps
	$(SWIFT) -warnings-as-errors -typecheck $(SOURCES)
	@plutil -lint Resources/Info.plist Resources/*.lproj/*.strings

dmg: app
	./scripts/package.sh dmg

release: app
	./scripts/package.sh release

showcase: app
	$(SWIFT) -O $(CORE) scripts/Showcase.swift scripts/Artwork.swift $(LIB) -o .build/Showcase
	./scripts/showcase.sh
