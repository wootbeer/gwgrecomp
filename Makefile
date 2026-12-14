# Geometry Wars: Galaxies recomp: build driver.
#
#   make tools                    build ModernGekko (runtime, recompiler, dolphin-tool)
#   make extract ROM=<disc>       extract your disc (ISO, RVZ, WBFS...) into game/RGLE7D
#   make recompile                recompile main.dol into a native module
#   make run                      run the game
#
# BACKEND=c|llvm (default c), TOOLCHAIN=auto|gcc|clang, RUN_ARGS="--graphics Vulkan"

GAME_ID      := RGLE7D
DOL_SHA1     := a09042346f63a1569fe51b5a6da8b65e2c4f31db

BUILD_TYPE   ?= Release
BACKEND      ?= c
TOOLCHAIN    ?= auto
JOBS         ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
RUN_ARGS     ?=

MG_DIR       := lib/ModernGekko
MG_BUILD     := build/moderngekko
PORT_BIN     := $(MG_BUILD)/moderngekko-port
DISC_TOOL    := $(MG_BUILD)/Binaries/dolphin-tool
GAME_DIR     := game/$(GAME_ID)
MODULES_DIR  := modules
USER_DIR     ?= user

.PHONY: help submodules patches tools extract verify recompile user-settings run clean-modules clean

help:
	@sed -n '2,9p' Makefile | sed 's/^# \{0,1\}//'

submodules:
	git submodule update --init --depth 1 $(MG_DIR)
	git -C $(MG_DIR) submodule update --init --depth 1 vendor/dolphin
	cd $(MG_DIR)/vendor/dolphin && git submodule update --init --recursive --depth 1 --jobs 4 \
		$$(git config -f .gitmodules --get-regexp 'submodule\..*\.path' | awk '{print $$2}' \
		   | grep -vE '^Externals/(Qt|FFmpeg-bin|mGBA/mgba|libadrenotools)$$')
	@$(MAKE) --no-print-directory patches

# Our changes to the submodules: lib-patches/<submodule>/*.patch, applied in
# order; one that is already applied is skipped.
patches:
	@$(call apply_patches,ModernGekko,$(MG_DIR))
	@$(call apply_patches,dolphin,$(MG_DIR)/vendor/dolphin)

# $(call apply_patches,<lib-patches subfolder>,<repo>): apply each patch that
# isn't applied yet.
define apply_patches
for p in lib-patches/$(1)/*.patch; do \
  [ -f "$$p" ] || continue; \
  if git -C $(2) apply --reverse --check "$(CURDIR)/$$p" 2>/dev/null; then echo "applied: $$p"; \
  else git -C $(2) apply "$(CURDIR)/$$p" && echo "applying: $$p" || exit 1; fi; \
done
endef

tools: patches
	cmake -S $(MG_DIR) -B $(MG_BUILD) -G Ninja -DCMAKE_BUILD_TYPE=$(BUILD_TYPE) \
		-DBUILD_TESTING=OFF -DMODERNGEKKO_ENABLE_DISC_TOOL=ON \
		-DMODERNGEKKO_WII_CLASSIC_CONTROLLERS=ON
	cmake --build $(MG_BUILD) --target moderngekko-port moderngekko-run dolphin-tool -j$(JOBS)

extract: | $(DISC_TOOL)
	@if [ -z "$(ROM)" ]; then echo "error: pass ROM=/path/to/your/disc (ISO, RVZ, WBFS...)" >&2; exit 1; fi
	@if [ ! -f "$(ROM)" ]; then echo "error: not found: $(ROM)" >&2; exit 1; fi
	rm -rf $(GAME_DIR).tmp
	$(DISC_TOOL) extract -q -g -i "$(ROM)" -o $(GAME_DIR).tmp
	@# dolphin-tool puts the game partition in DATA/
	@if [ -d $(GAME_DIR).tmp/DATA ]; then mv $(GAME_DIR).tmp/DATA $(GAME_DIR).new && rm -rf $(GAME_DIR).tmp; \
	 else mv $(GAME_DIR).tmp $(GAME_DIR).new; fi
	rm -rf $(GAME_DIR) && mkdir -p game && mv $(GAME_DIR).new $(GAME_DIR)
	@$(MAKE) --no-print-directory verify

$(DISC_TOOL):
	@echo "error: build the tools first: make tools" >&2; exit 1

verify:
	@test -f $(GAME_DIR)/sys/main.dol || { echo "error: no game at $(GAME_DIR); run make extract ROM=..." >&2; exit 1; }
	@sum=$$(sha1sum $(GAME_DIR)/sys/main.dol 2>/dev/null || shasum -a 1 $(GAME_DIR)/sys/main.dol); sum=$${sum%% *}; \
	 if [ "$$sum" != "$(DOL_SHA1)" ]; then \
	   echo "error: main.dol SHA-1 $$sum is not Geometry Wars: Galaxies (USA) $(GAME_ID) ($(DOL_SHA1))" >&2; exit 1; \
	 fi; echo "main.dol OK ($(GAME_ID))"

recompile: verify
	$(PORT_BIN) build $(GAME_DIR) --backend $(BACKEND) --toolchain $(TOOLCHAIN) --output $(MODULES_DIR)

# Our default game settings (the Lambda unlock), unless the user has their own.
user-settings:
	@mkdir -p $(USER_DIR)/GameSettings
	@[ -f $(USER_DIR)/GameSettings/$(GAME_ID).ini ] || cp config/GameSettings/$(GAME_ID).ini $(USER_DIR)/GameSettings/

run: verify user-settings
	$(PORT_BIN) run $(GAME_DIR) --backend $(BACKEND) --toolchain $(TOOLCHAIN) --output $(MODULES_DIR) \
		-- --user-dir $(USER_DIR) $(RUN_ARGS)

clean-modules:
	rm -rf $(MODULES_DIR)

clean: clean-modules
	rm -rf build
