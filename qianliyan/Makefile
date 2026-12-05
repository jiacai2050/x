.PHONY: all core test macos run dist wasm web clean

all: core macos

core:
	zig build

test:
	zig build test --summary all

macos: core
	cd macos && swift build

run: core
	cd macos && swift run

dist:
	bash scripts/package.sh

WASM_DEPLOY_DIR ?= ../docs/qianliyan/wasm

wasm:
	zig build wasm
	cp -f zig-out/web/qianliyan.wasm wasm/qianliyan.wasm
	mkdir -p $(WASM_DEPLOY_DIR)
	cp -f wasm/index.html $(WASM_DEPLOY_DIR)/index.html
	cp -f wasm/sw.js $(WASM_DEPLOY_DIR)/sw.js
	cp -f wasm/manifest.webmanifest $(WASM_DEPLOY_DIR)/manifest.webmanifest
	cp -f zig-out/web/qianliyan.wasm $(WASM_DEPLOY_DIR)/qianliyan.wasm

web: wasm
	@echo "Serving Qianliyan Web at http://localhost:8000"
	python3 -m http.server 8000 --directory wasm

clean:
	rm -rf zig-out .zig-cache dist macos/.build
	cd macos && swift package reset
