# Geometry Wars: Galaxies recomp: build driver.
#
#   make tools                    build ModernGekko (runtime, recompiler, dolphin-tool)
#   make extract ROM=<disc>       extract your disc (ISO, RVZ, WBFS...) into game/RGLE7D
#   make run                      run the game
#   make launch                   open the launcher (settings, Hacks page, netplay)
#
# RUN_ARGS="--graphics Vulkan". The game's code is translated from your disc as
# it runs. `make recompile` still compiles it ahead into a module, which is
# slower to play (BUILDING.md, "A module compiled ahead"); USE_MODULE=1 plays with it.
# For recompile: BACKEND=c|llvm (default c), TOOLCHAIN=auto|gcc|clang.

GAME_ID      := RGLE7D
# main.dol of the only version the recompiled code is made from.
DOL_SHA256 := 58649fdf286dd9cfa04dc7f9c8b7e0f8faae0cdf62f03d11167312db815d0592
DOL_SHA1     := a09042346f63a1569fe51b5a6da8b65e2c4f31db

BUILD_TYPE   ?= Release
BACKEND      ?= c
TOOLCHAIN    ?= auto
JOBS         ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
RUN_ARGS     ?=
USE_MODULE   ?= 0
# The online leaderboard server built in (leaderboard/README.md); empty:
# players enter one under Settings > Online.
LEADERBOARD_URL ?= https://gwg-leaderboard.wootbeer.workers.dev
# The netplay join-code and public-games server built in
# (tools/matchmaker/README.md); empty: players join by address
# (GWG_MATCHMAKER sets one for a launch).
MATCHMAKER_URL ?= https://gwg-match.wootbeer.workers.dev
# The port's version (VERSION; a release's tag is v<it>), and where the
# update check looks for newer releases.
APP_VERSION  := $(shell cat VERSION)
RELEASES_REPO ?= wootbeer/gwgrecomp

MG_DIR       := lib/ModernGekko
GAME_NAME    := Geometry Wars: Galaxies
MG_BUILD     := build/moderngekko
PORT_BIN     := $(MG_BUILD)/moderngekko-port
DISC_TOOL    := $(MG_BUILD)/Binaries/dolphin-tool
GAME_DIR     := game/$(GAME_ID)
MODULES_DIR  := modules
# Which paths of the game's code run most, for clang (BUILDING.md "Profile").
PROFILE_ARGS := --module-profile config/ModuleProfiles/$(GAME_ID).profdata
USER_DIR     ?= user

.PHONY: help submodules android-submodules patches tools extract verify recompile user-settings run launch package clean-modules clean

help:
	@sed -n '2,13p' Makefile | sed 's/^# \{0,1\}//'

submodules:
	git submodule update --init --depth 1 $(MG_DIR) external/SPIRV-Headers
	git -C $(MG_DIR) submodule update --init --depth 1 vendor/dolphin
	cd $(MG_DIR)/vendor/dolphin && git submodule update --init --recursive --depth 1 --jobs 4 \
		$$(git config -f .gitmodules --get-regexp 'submodule\..*\.path' | awk '{print $$2}' \
		   | grep -vE '^Externals/(Qt|FFmpeg-bin|mGBA/mgba|libadrenotools)$$')
	@$(MAKE) --no-print-directory patches

# The Android build also needs Dolphin's libadrenotools (android/README.md).
android-submodules:
	git -C $(MG_DIR)/vendor/dolphin submodule update --init --recursive --depth 1 Externals/libadrenotools

# Our changes to the submodules: lib-patches/ModernGekko for ModernGekko,
# lib-patches/dolphin for its Dolphin, lib-patches/DolRecomp for the DolRecomp
# inside that. See tools/apply-patches.sh.
patches:
	@sh tools/apply-patches.sh lib-patches/ModernGekko $(MG_DIR)
	@sh tools/apply-patches.sh lib-patches/dolphin $(MG_DIR)/vendor/dolphin
	@sh tools/apply-patches.sh lib-patches/DolRecomp $(MG_DIR)/vendor/dolphin/DolRecomp

# Always Dolphin's own copies of these, whatever this system has, so that the
# programs run on others too. (-U: a build folder made before this has chosen.)
BUNDLED := FMT glslang pugixml ENET xxhash BZip2 LibLZMA ZSTD ZLIB minizip-ng LZO lz4 SPNG \
	LibUSB SFML MBEDTLS CURL HIDAPI

tools: patches
	cmake -S $(MG_DIR) -B $(MG_BUILD) -G Ninja -DCMAKE_BUILD_TYPE=$(BUILD_TYPE) \
		$(foreach l,$(BUNDLED),-U$(l)_TYPE -U$(l)_FOUND) \
		-DUSE_SYSTEM_LIBS=OFF -DUSE_SYSTEM_ICONV=AUTO -DCMAKE_BUILD_RPATH='$$ORIGIN/lib' \
		-DBUILD_TESTING=OFF -DMODERNGEKKO_ENABLE_DISC_TOOL=ON \
		-DMODERNGEKKO_WII_CLASSIC_CONTROLLERS=ON -DMODERNGEKKO_USER_DIRECTORY_NAME=gwgrecomp \
		-DMODERNGEKKO_FRONTEND_NAME="$(GAME_NAME)" -DMODERNGEKKO_DEFAULT_WINDOW_TITLE="$(GAME_NAME)" \
		-DMODERNGEKKO_REQUIRED_DISC_ID=$(GAME_ID) -DMODERNGEKKO_REQUIRED_DOL_SHA256=$(DOL_SHA256) \
		-DMODERNGEKKO_LEADERBOARD_URL="$(LEADERBOARD_URL)" \
		-DMODERNGEKKO_MATCHMAKER_URL="$(MATCHMAKER_URL)" \
		-DMODERNGEKKO_APP_VERSION="$(APP_VERSION)" -DMODERNGEKKO_RELEASES_REPO="$(RELEASES_REPO)" \
		-DMODERNGEKKO_BUILD_COMMIT="$(shell git rev-parse --short HEAD 2>/dev/null)" \
		-DGWG_LSFG_DIR=$(CURDIR)/lib/lsfg -DGWG_SPIRV_HEADERS=$(CURDIR)/external/SPIRV-Headers/include
	cmake --build $(MG_BUILD) --target moderngekko-port moderngekko-run moderngekko-launcher dolphin-tool -j$(JOBS)
	@# The window icon (X11 reads icon.png beside the program).
	cp icons/app.png $(MG_BUILD)/icon.png
	@# Its pictures in Steam (the launcher's Add to Steam).
	mkdir -p $(MG_BUILD)/steam && cp icons/steam/*.png $(MG_BUILD)/steam/
	@# The game's settings, put in the user folder at the first start.
	mkdir -p $(MG_BUILD)/defaults && cp -r config/GameSettings config/Hacks config/CodeAddresses $(MG_BUILD)/defaults/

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
	$(PORT_BIN) build $(GAME_DIR) $(PROFILE_ARGS) --backend $(BACKEND) --toolchain $(TOOLCHAIN) --output $(MODULES_DIR)

# Our default game settings (the Lambda unlock) and code list (the Hacks
# page), unless the user has their own.
user-settings:
	@mkdir -p $(USER_DIR)/GameSettings $(USER_DIR)/Hacks
	@[ -f $(USER_DIR)/GameSettings/$(GAME_ID).ini ] || cp config/GameSettings/$(GAME_ID).ini $(USER_DIR)/GameSettings/
	@[ -f $(USER_DIR)/Hacks/$(GAME_ID).txt ] || cp config/Hacks/$(GAME_ID).txt $(USER_DIR)/Hacks/

# The module to play with: "none" translates the code as it runs.
FIND_MODULE = module=none; if [ "$(USE_MODULE)" = 1 ]; then \
	module=$$(head -1 $(MODULES_DIR)/$(GAME_ID)/active-module.txt 2>/dev/null); \
	[ -f "$$module" ] || { echo "error: no module yet; run make recompile" >&2; exit 1; }; \
	module=$$(realpath "$$module"); fi

run: verify user-settings
	@$(FIND_MODULE); $(MG_BUILD)/moderngekko-run --game $(GAME_DIR) --module "$$module" --user-dir $(USER_DIR) $(RUN_ARGS)

# The launcher keeps its settings in user/ beside it (portable mode), so it
# gets the game and the default settings there.
launch: verify user-settings
	@$(MAKE) --no-print-directory user-settings USER_DIR=$(MG_BUILD)/user
	@[ -f $(MG_BUILD)/user/default-game.txt ] || echo "$(abspath $(GAME_DIR))" > $(MG_BUILD)/user/default-game.txt
	@$(FIND_MODULE); STATICRECOMP_MODULE="$$module" $(MG_BUILD)/ModernGekko

clean-modules:
	rm -rf $(MODULES_DIR)

clean: clean-modules
	rm -rf build

# A release for players: nothing of the game in it, nothing to compile.
# See tools/package.py for what is in it.
package: tools
	python3 tools/package.py
