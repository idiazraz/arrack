CFLAGS := -arch x86_64 -mmacosx-version-min=15.0 -O2 -Wall -Wextra
COCOA  := -dynamiclib -framework Cocoa -framework Metal -framework QuartzCore
MINGW  := engine/mingw/bin/x86_64-w64-mingw32-clang
all: build/doctor build/winbridge.dylib build/arrack-addon.dylib build/sendlink
build:
	mkdir -p $@
build/doctor: src/doctor.m | build
	clang $(CFLAGS) -fobjc-arc -framework Foundation -framework Metal -o $@ $<
build/winbridge.dylib: src/winbridge.m src/fps.m src/keys.m src/cpus.c src/audio.c | build
	clang $(CFLAGS) $(COCOA) -framework CoreAudio -framework AudioToolbox -o $@ src/winbridge.m src/fps.m src/keys.m src/cpus.c src/audio.c
# The same with what DirectX 12 needs, for bin/build-dx12.
build/winbridge-dx12.dylib: src/dx12.m src/winbridge.m src/fps.m src/keys.m src/cpus.c src/audio.c | build
	clang $(CFLAGS) $(COCOA) -fno-builtin -framework CoreAudio -framework AudioToolbox -undefined dynamic_lookup -o $@ $(filter %.m %.c,$^)
build/sendlink: src/sendlink.m | build
	clang $(CFLAGS) -fobjc-arc -framework Cocoa -o $@ $<
build/capture.dylib: tests/capture.m | build
	clang $(CFLAGS) $(COCOA) -fobjc-arc -o $@ $<
build/d3d11.exe: tests/d3d11.c | build
	$(MINGW) -O2 -Wall $< -o $@ -ld3d11 -ldxgi -ld3dcompiler_47 -luuid -luser32
build/dx12.exe build/dx12-churn.exe: build/%.exe: tests/%.c | build
	$(MINGW) -O2 -Wall -Wno-missing-braces -o $@ $< -ld3d12 -ld3d11 -ldxgi -ld3dcompiler_47 -luuid -luser32 -lgdi32
build/tess.exe: tests/tess.c | build
	$(MINGW) -O2 -Wall $< -o $@ -ld3d11 -ld3dcompiler_47 -luuid
build/sound.exe: tests/sound.c | build
	$(MINGW) -O2 -Wall $< -o $@ -lole32
doctor: build/doctor
	./build/doctor
test: all
	bash -n bin/arrack-run
	build/audio-policy
	tests/run.sh
	tests/mods.sh
	tests/select.sh
	tests/freeze.sh
	tests/compat.sh
	tests/app.sh
	tests/install.sh
# Needs the unpacked engine. Shows a small window for 4 seconds.
test-gpu: all build/capture.dylib build/d3d11.exe
	tests/gpu.sh
# Needs bin/build-dx12. Shows a small window for a moment.
test-dx12: build/dx12.exe build/dx12-churn.exe
	tests/dx12.sh
build/fakesteam/steamclient.dylib: tests/fakesteam.cpp
	mkdir -p $(@D)
	clang++ $(CFLAGS) -Wno-unused-parameter -dynamiclib -o $@ $<
build/bridge64.exe: tests/bridge.c | build
	$(MINGW) -O1 -Wall -o $@ $<
build/bridge32.exe: tests/bridge.c | build
	engine/mingw/bin/i686-w64-mingw32-clang -O1 -Wall -o $@ $<
BRIDGE_TESTS := build/fakesteam/steamclient.dylib build/bridge64.exe build/bridge32.exe
test-bridge: $(BRIDGE_TESTS)
	tests/bridge.sh
# Needs Steam running and signed in.
test-steam: $(BRIDGE_TESTS)
	tests/bridge.sh --steam
build/arrack-addon.dylib: addon/addon.c addon/finder.c addon/finder.h | build
	clang $(CFLAGS) -dynamiclib -framework CoreServices -o $@.new addon/addon.c addon/finder.c
	mv -f $@.new $@  # Steam may have the old one open
build/addon-test: tests/addon.c addon/addon.c addon/finder.c addon/finder.h | build
	clang $(CFLAGS) -DARRACK_TESTING -framework CoreServices -o $@ tests/addon.c addon/addon.c addon/finder.c
# Loads Steam's library into a test process. The running Steam isn't touched.
build/links-test: tests/links.m | build
	clang $(CFLAGS) -Wno-deprecated-declarations -framework Cocoa -o $@ $<
test-addon: build/arrack-addon.dylib build/addon-test build/links-test
	ARRACK_KEEP_LINKS=1 DYLD_INSERT_LIBRARIES=build/arrack-addon.dylib build/links-test
	build/addon-test "$(HOME)/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS/steamclient.dylib"
M32 := engine/mingw/bin/i686-w64-mingw32-clang
build/winsteam/steam.exe: winsteam/steam.c winsteam/verisign-g5.h
	mkdir -p $(@D)
	$(MINGW) -O2 -Wall -Wno-cast-function-type -municode -mwindows -o $@ $< -luser32 -ladvapi32 -lcrypt32 -lntdll
build/winsteam/steamclient64.dll: winsteam/steamclient.c winsteam/steamclient.def
	mkdir -p $(@D)
	$(MINGW) -O2 -Wall -shared -o $@ $^
build/winsteam/steamclient.dll: winsteam/steamclient.c winsteam/steamclient.def
	mkdir -p $(@D)
	$(M32) -O2 -Wall -shared -o $@ $^
build/winsteam/iscriptevaluator.exe: winsteam/evaluator.c
	mkdir -p $(@D)
	$(M32) -O2 -Wall -Wno-format-truncation -mwindows -o $@ $< -ladvapi32
winsteam: build/winsteam/iscriptevaluator.exe build/winsteam/steam.exe build/winsteam/steamclient64.dll build/winsteam/steamclient.dll
build/game64.exe: tests/game.c | build
	$(MINGW) -O1 -Wall -o $@ $<
build/game32.exe: tests/game.c | build
	$(M32) -O1 -Wall -o $@ $<
build/wow64.exe: tests/wow64.c | build
	$(M32) -O2 -Wall -o $@ $<
# 32-bit system calls. Needs the unpacked engine, shows no window.
.PHONY: test-wow64
test-wow64: build/wow64.exe
	tests/wow64.sh
build/sync.exe: tests/sync.c | build
	$(MINGW) -O2 -Wall -o $@ $<
build/setup.exe: tests/setup.c | build
	$(MINGW) -O1 -Wall -o $@ $<
test-setup: winsteam build/setup.exe build/fakesteam/steamclient.dylib
	tests/setup.sh
# The whole Play path with a stand-in Steam: tool, new prefix, steam.exe, game, bridge.
test-play: winsteam build/fakesteam/steamclient.dylib build/game64.exe build/game32.exe
	tests/play.sh
build/keys-test: tests/keys.m src/keys.m | build
	clang $(CFLAGS) -framework Cocoa -framework Carbon -o $@ tests/keys.m src/keys.m
test-keys: build/keys-test
	build/keys-test
.PHONY: test-dx12 test-keys test-setup winsteam test-play all doctor test test-gpu test-bridge test-steam test-addon

.PHONY: test-audio
test-audio: build/winbridge.dylib build/sound.exe
	tests/audio.sh

build/audio-policy: tests/audio-policy.c src/audio.c | build
	clang $(CFLAGS) -Wno-unused-function -framework CoreAudio -o $@ $<
test: build/audio-policy

build/displays.exe: tests/displays.c | build
	$(MINGW) -O2 -Wall $< -o $@
build/screen.exe build/shapes.exe: build/%.exe: tests/%.c | build
	$(MINGW) -O2 -Wall $< -o $@ -luser32 -lgdi32
DX11_CHECKS := build/bias.exe build/clear.exe build/empty.exe build/cbuffer.exe build/cracks.exe build/rebind.exe build/uploads.exe build/loops.exe build/outputs.exe build/refused.exe build/tess.exe
$(filter-out build/tess.exe,$(DX11_CHECKS)): build/%.exe: tests/%.c | build
	$(MINGW) -O2 -Wall $< -o $@ -ld3d11 -ld3dcompiler_47 -luuid
.PHONY: test-dx11
test-dx11: $(DX11_CHECKS) build/winbridge.dylib
	tests/dx11.sh

build/aim.exe build/edge.exe: build/%.exe: tests/%.c | build
	$(MINGW) -O2 -Wall $< -o $@ -luser32 -lgdi32
build/aim: tests/aim.m | build
	clang $(CFLAGS) -fobjc-arc -Wno-deprecated-declarations -framework Cocoa -framework IOKit -o $@ $<
.PHONY: test-aim
test-aim: build/aim.exe build/edge.exe build/aim
	tests/aim.sh

APP_SOURCES := $(wildcard app/Sources/*.swift)
build/ArrackApp: $(APP_SOURCES) | build
	swiftc -target x86_64-apple-macosx15.0 -O -parse-as-library -framework Cocoa -framework SwiftUI -framework UniformTypeIdentifiers -framework CoreServices -o $@ $(APP_SOURCES)
.PHONY: app test-app
app: build/ArrackApp
test-app: build/ArrackApp
	build/ArrackApp --self-test
	tests/app.sh
