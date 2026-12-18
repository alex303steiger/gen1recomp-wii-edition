#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$ROOT/build/wii}"
WIILOVE_DIR="$BUILD_ROOT/wiilove"
WIILOVE_COMMIT="6b1d7e73959ef11fa8fc0df2e878ff8576acb0f3"
PATCHES=(
  "$ROOT/wii/patches/0001-wiilove-filesystem-api.patch"
  "$ROOT/wii/patches/0002-wiilove-sol2-optional-emplace.patch"
  "$ROOT/wii/patches/0003-wiilove-startup-diagnostics.patch"
  "$ROOT/wii/patches/0007-wiilove-texture-upload.patch"
  "$ROOT/wii/patches/0008-wiilove-image-data-and-hash.patch"
)

fail() {
  printf 'Wii build setup error: %s\n' "$*" >&2
  exit 1
}

: "${DEVKITPRO:?Set DEVKITPRO to your devkitPro installation}"
: "${DEVKITPPC:?Set DEVKITPPC to your devkitPPC installation}"
command -v git >/dev/null 2>&1 || fail "git is required"
command -v make >/dev/null 2>&1 || fail "GNU make is required"
command -v zip >/dev/null 2>&1 || fail "zip is required to package the Homebrew Channel app"
command -v powerpc-eabi-gcc >/dev/null 2>&1 || fail "powerpc-eabi-gcc is not on PATH"
command -v powerpc-eabi-nm >/dev/null 2>&1 || fail "powerpc-eabi-nm is not on PATH"
command -v powerpc-eabi-readelf >/dev/null 2>&1 || fail "powerpc-eabi-readelf is not on PATH"

# WiiLÖVE's Makefile depends on these exact packages from htv-dkp-libs.
if command -v pacman >/dev/null 2>&1; then
  missing=()
  for pkg in libogc-mod libfat-mod-ogc wii-luajit wii-audiogc wii-grrlib-mod ppc-freetype; do
    pacman -Q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
  done
  if (("${#missing[@]}" > 0)); then
    printf 'Missing WiiLÖVE packages: %s\n' "${missing[*]}" >&2
    cat >&2 <<'REPO_HELP'
The archived WiiLÖVE dependency repository is not part of the default devkitPro
package set. If you choose to use it, add this repository above [dkp-libs] in
the devkitPro MSYS2 pacman.conf:

[htv-dkp-libs]
SigLevel = Optional TrustedOnly
Server = https://raw.githubusercontent.com/HTV04/htv-dkp-libs/main/repo

Then refresh packages with: pacman -Syu

WARNING: these WiiLÖVE packages are archived (2022). Their compatibility with
the currently installed devkitPPC toolchain must be confirmed by a real build.
REPO_HELP
    exit 2
  fi
fi

for patch in "${PATCHES[@]}"; do
  [[ -f "$patch" ]] || fail "missing runtime patch: $patch"
done
mkdir -p "$BUILD_ROOT"

if [[ ! -d "$WIILOVE_DIR/.git" ]]; then
  git clone https://github.com/HTV04/wiilove.git "$WIILOVE_DIR"
fi

git -C "$WIILOVE_DIR" fetch --depth 1 origin "$WIILOVE_COMMIT"
git -C "$WIILOVE_DIR" checkout --detach "$WIILOVE_COMMIT"
git -C "$WIILOVE_DIR" reset --hard "$WIILOVE_COMMIT"
git -C "$WIILOVE_DIR" clean -fdx
for patch in "${PATCHES[@]}"; do
  git -C "$WIILOVE_DIR" apply --check "$patch" || fail "runtime patch does not apply cleanly: $patch"
  git -C "$WIILOVE_DIR" apply "$patch"
done

# Do not use WiiLÖVE's embedded legacy boot script. It owns a blocking
# love.run() contract, while this game supplies a modern per-frame callback.
# Drive the game entry point directly from native main.cpp so the lifetime
# of the callback is explicit and independently logged.
python3 - "$WIILOVE_DIR/src/wiilove/main.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()

include = '#include "boot_lua.h"'
if source.count(include) != 1:
    raise SystemExit("unexpected WiiLÖVE main.cpp boot_lua include")
source = source.replace(include, "", 1)

old = 'lua.script(std::string(boot_lua, boot_lua + boot_lua_size), "WiiLÖVE Boot", sol::load_mode::text);'
new = r'''lua.set_function("wiiStartupLog", [](const std::string &message) {
			love::filesystem::logStartup(message.c_str());
		});

		lua.script(R"lua(
wiiStartupLog("07: direct game bootstrap entered")

-- Recreate the boot setup that WiiLÖVE's embedded boot.lua normally provides.
-- The game is stored under data/, while the process working directory is the
-- app root. Without this path, the very first require("src.platform.WiiCompat")
-- fails before the launcher can draw.
package.path = "save/?.lua;save/?/init.lua;data/?.lua;data/?/init.lua"
package.cpath = ""

-- The Homebrew Channel does not pass LOVE desktop command-line arguments.
arg = arg or {}
love.arg = love.arg or {}
if type(love.arg.parseGameArguments) ~= "function" then
  love.arg.parseGameArguments = function(args) return args or {} end
end

-- WiiLÖVE's boot script also installs the callback dispatcher. The game keeps
-- and extends this table during main.lua initialization.
love.handlers = setmetatable({
  wiimoteconnected = function(w)
    if love.wiimoteconnected then return love.wiimoteconnected(w) end
  end,
  wiimotedisconnected = function(w)
    if love.wiimotedisconnected then return love.wiimotedisconnected(w) end
  end,
  gamepadpressed = function(j, b)
    if love.gamepadpressed then return love.gamepadpressed(j, b) end
  end,
  gamepadreleased = function(j, b)
    if love.gamepadreleased then return love.gamepadreleased(j, b) end
  end,
  gamepadaxis = function(j, a, v)
    if love.gamepadaxis then return love.gamepadaxis(j, a, v) end
  end,
  keypressed = function(b, s, r)
    if love.keypressed then return love.keypressed(b, s, r) end
  end,
  keyreleased = function(b, s)
    if love.keyreleased then return love.keyreleased(b, s) end
  end,
  textinput = function(t)
    if love.textinput then return love.textinput(t) end
  end,
  textedited = function(t, s, l)
    if love.textedited then return love.textedited(t, s, l) end
  end,
  homepressed = function(w)
    if love.homepressed then return love.homepressed(w) end
  end,
}, {
  __index = function(_, name)
    error("Unknown event: " .. tostring(name))
  end,
})

wiiStartupLog("07a: WiiLÖVE package paths, arguments, and event handlers configured")
local main, loadError = love.filesystem.load("main.lua")
assert(main, loadError or "could not load data/main.lua")
wiiStartupLog("08: data/main.lua loaded")
main()
wiiStartupLog("09: data/main.lua initialized callbacks")
local frame = love.run()
assert(type(frame) == "function", "game love.run() did not return a frame callback")
wiiStartupLog("10: game frame callback created")
local frameCount = 0
while true do
  local result = frame()
  frameCount = frameCount + 1
  if frameCount == 1 then
    wiiStartupLog("11: first game frame completed")
  end
  if _G.WII_HOME_PRESSED then
    wiiStartupLog("12: HOME requested exit")
    break
  end
  -- A non-HOME quit must not silently terminate the native application.
  -- The HOME handler is the only supported exit path on this target.
end
)lua", "Gen1Recomp Wii Main Loop", sol::load_mode::text);'''
if source.count(old) != 1:
    raise SystemExit("unexpected WiiLÖVE main.cpp embedded boot invocation")
source = source.replace(old, new, 1)
path.write_text(source)
PY

# The pinned WiiLÖVE source uses C-string map keys, but Lua supplies
# std::string keys. Apply these two exact type substitutions after the
# upstream patches so line-number drift cannot break the build.
python3 - "$WIILOVE_DIR/src/wiilove/modules/wiimote.cpp" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
source = path.read_text()
replacements = {
    "std::map<const char *, int> buttonMap = {":
        "std::map<std::string, int> buttonMap = {",
    "std::map<const char *, int> classicButtonMap = {":
        "std::map<std::string, int> classicButtonMap = {",
}
for old, new in replacements.items():
    if source.count(old) != 1:
        raise SystemExit(f"expected exactly one occurrence of {old!r}")
    source = source.replace(old, new, 1)
path.write_text(source)
PY

# WiiLÖVE's archived libogc-mod uses legacy linker symbols. Do not mix
# the modern stock libogc archive into this link: it brings a second CRT and
# newlib syscall implementation, causing duplicate __system_argv and locks.
# libogc-mod's CRT exports the legacy _start symbol, while the modern
# devkitPPC linker script names __app_start as its default entry. Select the
# actual libogc-mod CRT entry explicitly and force its archive member to link.
# The devkitPPC Wii linker script provides __bss_end, but its default
# __Arena1Lo points immediately after BSS. libogc-mod uses that arena for its
# 1 MiB kernel workspace during SYS_Init(), before creating the main thread.
# Match libogc's Wii defaults: reserve a 512 KiB main stack and 16 KiB interrupt stack, then start the heap AFTER them.
# Arena1Hi stops before the GX FIFO register window at __gxregs.
if ! grep -Fq -- '-Wl,-e,_start' "$WIILOVE_DIR/Makefile"; then
  cat >> "$WIILOVE_DIR/Makefile" <<'MAKE'
LDFLAGS += -Wl,-e,_start -Wl,-u,_start \
  -Wl,--defsym=__stack_end=__bss_end \
  -Wl,--defsym=__stack_addr=__bss_end+0x80000 \
  -Wl,--defsym=__intrstack_end=__bss_end+0x80000 \
  -Wl,--defsym=__intrstack_addr=__bss_end+0x84000 \
  -Wl,--defsym=__Arena1Lo=__bss_end+0x84000 \
  -Wl,--defsym=__Arena1Hi=0x817FEFF0 \
  -Wl,--defsym=__gxregs=0x817FF000 \
  -Wl,--defsym=__end__=__bss_end+0x84000
MAKE
fi
grep -Fq -- '-Wl,-e,_start' "$WIILOVE_DIR/Makefile" || fail "missing libogc-mod CRT entry selection"
grep -Fq -- '-Wl,-u,_start' "$WIILOVE_DIR/Makefile" || fail "missing forced libogc-mod CRT startup object"
for symbol in __stack_addr __stack_end __intrstack_addr __intrstack_end __Arena1Lo __Arena1Hi __gxregs __end__; do
  grep -Fq -- "--defsym=$symbol" "$WIILOVE_DIR/Makefile" || fail "missing legacy linker definition: $symbol"
done

printf '\nBuilding pinned WiiLÖVE runtime...\n'
make -C "$WIILOVE_DIR" WIILOVE_BUILD=debug WIILOVE_MODE=debug

ELF="$WIILOVE_DIR/bin/wiilove.elf"
DOL="$WIILOVE_DIR/bin/wiilove.dol"
[[ -s "$ELF" ]] || fail "WiiLÖVE did not produce $ELF"
[[ -s "$DOL" ]] || fail "WiiLÖVE did not produce $DOL"

# Never package a DOL whose ELF entry point does not resolve to libogc-mod's
# startup routine. This catches the old __app_start fallback that produced a
# DOL but froze before the application could initialize.
ENTRY_HEX="$(powerpc-eabi-readelf -h "$ELF" | sed -n 's/.*Entry point address: *//p')"
START_HEX="$(powerpc-eabi-nm -n "$ELF" | awk '$3 == "_start" && !found { print $1; found=1 }')"
[[ -n "$ENTRY_HEX" ]] || fail "could not read the ELF entry point"
[[ -n "$START_HEX" ]] || fail "libogc-mod CRT symbol _start is missing from the ELF"
ENTRY_VALUE=$((ENTRY_HEX))
START_VALUE=$((16#$START_HEX))
(( ENTRY_VALUE == START_VALUE )) || fail "ELF entry point $ENTRY_HEX does not match libogc-mod CRT _start 0x$START_HEX"

printf 'Verified Wii startup entry: _start at 0x%s\n' "$START_HEX"

# Read the linked addresses and reject a DOL whose kernel heap overlaps the
# main/interrupt stacks or whose heap reaches into the GX register window.
symbol_hex() {
  powerpc-eabi-nm -n "$ELF" | awk -v name="$1" '$3 == name { print $1; exit }'
}
STACK_END_HEX="$(symbol_hex __stack_end)"
STACK_ADDR_HEX="$(symbol_hex __stack_addr)"
INTR_END_HEX="$(symbol_hex __intrstack_end)"
INTR_ADDR_HEX="$(symbol_hex __intrstack_addr)"
ARENA_LO_HEX="$(symbol_hex __Arena1Lo)"
ARENA_HI_HEX="$(symbol_hex __Arena1Hi)"
GXREGS_HEX="$(symbol_hex __gxregs)"
for pair in STACK_END STACK_ADDR INTR_END INTR_ADDR ARENA_LO ARENA_HI GXREGS; do
  var="${pair}_HEX"
  [[ -n "${!var}" ]] || fail "missing linked memory-layout symbol: ${pair}"
done
STACK_END=$((16#$STACK_END_HEX))
STACK_ADDR=$((16#$STACK_ADDR_HEX))
INTR_END=$((16#$INTR_END_HEX))
INTR_ADDR=$((16#$INTR_ADDR_HEX))
ARENA_LO=$((16#$ARENA_LO_HEX))
ARENA_HI=$((16#$ARENA_HI_HEX))
GXREGS=$((16#$GXREGS_HEX))
(( STACK_END < STACK_ADDR )) || fail "main-thread stack has invalid bounds"
(( STACK_ADDR - STACK_END == 0x80000 )) || fail "libogc Wii main-thread stack must be 512 KiB"
(( STACK_ADDR == INTR_END )) || fail "main-thread and interrupt stacks are not contiguous"
(( INTR_END < INTR_ADDR )) || fail "interrupt stack has invalid bounds"
(( INTR_ADDR - INTR_END == 0x4000 )) || fail "libogc Wii interrupt stack must be 16 KiB"
(( ARENA_LO >= INTR_ADDR )) || fail "kernel heap starts inside the reserved interrupt stack"
(( ARENA_HI > ARENA_LO )) || fail "MEM1 heap has invalid bounds"
(( GXREGS >= ARENA_HI )) || fail "MEM1 heap overlaps the GX register window"
printf 'Verified MEM1 layout: main stack %s-%s, IRQ stack %s-%s, heap %s-%s, GX %s\n' \
  "$STACK_END_HEX" "$STACK_ADDR_HEX" "$INTR_END_HEX" "$INTR_ADDR_HEX" \
  "$ARENA_LO_HEX" "$ARENA_HI_HEX" "$GXREGS_HEX"

APP_DIR="$ROOT/dist/wii/apps/Gen1Recomp"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/data" "$APP_DIR/save"

cp "$DOL" "$APP_DIR/boot.dol"
cp "$ROOT/wii/homebrew-icon.png" "$APP_DIR/icon.png"
cp "$ROOT/main.lua" "$APP_DIR/data/main.lua"
cp "$ROOT/conf.lua" "$APP_DIR/data/conf.lua"
cp -R "$ROOT/src" "$ROOT/assets" "$ROOT/data" "$APP_DIR/data/"

cat > "$APP_DIR/meta.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<app version="1">
  <name>Gen1Recomp Wii Edition</name>
  <version>0.1.0-dev</version>
  <coder>Gen1Recomp Wii Port</coder>
  <short_description>Gen1Recomp homebrew port for Nintendo Wii</short_description>
  <long_description>Development build. Requires a supported, user-supplied game ROM. Not a public release.</long_description>
</app>
XML

mkdir -p "$ROOT/dist/wii"
(
  cd "$ROOT/dist/wii"
  zip -qr -9 "$ROOT/dist/gen1recomp-wii-homebrew-dev.zip" apps/Gen1Recomp
)

# Validate the exact archive that will be copied to the SD card. Check ZIP CRCs,
# the HBC folder layout, required runtime files, XML metadata, and icon geometry.
python3 - "$ROOT/dist/gen1recomp-wii-homebrew-dev.zip" "$APP_DIR" <<'PY'
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree
import struct
import sys

archive = Path(sys.argv[1])
app_dir = Path(sys.argv[2])
prefix = "apps/Gen1Recomp/"
required = (
    "boot.dol",
    "icon.png",
    "meta.xml",
    "data/main.lua",
    "data/conf.lua",
    "data/src/platform/WiiCompat.lua",
)
if not archive.is_file() or archive.stat().st_size == 0:
    raise SystemExit("Homebrew package is missing or empty")

with ZipFile(archive) as zf:
    bad = zf.testzip()
    if bad:
        raise SystemExit(f"ZIP CRC failure: {bad}")
    names = set(zf.namelist())
    missing = [prefix + name for name in required if prefix + name not in names]
    if missing:
        raise SystemExit("Homebrew package is missing: " + ", ".join(missing))
    boot = zf.read(prefix + "boot.dol")
    icon = zf.read(prefix + "icon.png")
    metadata = zf.read(prefix + "meta.xml")
    if not boot:
        raise SystemExit("boot.dol is empty")
    if boot != (app_dir / "boot.dol").read_bytes():
        raise SystemExit("archived boot.dol differs from staged boot.dol")
    if icon[:8] != b"\\x89PNG\\r\\n\\x1a\\n" or len(icon) < 24:
        raise SystemExit("icon.png is not a valid PNG")
    width, height = struct.unpack(">II", icon[16:24])
    if (width, height) != (128, 48):
        raise SystemExit(f"Homebrew icon must be 128x48, got {width}x{height}")
    root = ElementTree.fromstring(metadata)
    if root.tag != "app" or root.findtext("name") != "Gen1Recomp Wii Edition":
        raise SystemExit("meta.xml does not identify Gen1Recomp Wii Edition")
    if boot != (app_dir / "boot.dol").read_bytes():
        raise SystemExit("boot.dol archive verification mismatch")

print(f"Verified Homebrew package: {archive}")
print(f"  ZIP CRC: clean; boot.dol: {len(boot):,} bytes; icon: {width}x{height}; metadata: valid")
print(f"  Required files: {len(required)} present")
PY

printf '\\nCreated and verified development package:\\n%s\\n' "$ROOT/dist/gen1recomp-wii-homebrew-dev.zip"
printf 'This is a development build, not a verified release. Hardware testing is still required.\n'
