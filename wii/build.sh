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

# WiiLÖVE's archived libogc-mod uses legacy linker symbols. Do not mix
# the modern stock libogc archive into this link: it brings a second CRT and
# newlib syscall implementation, causing duplicate __system_argv and locks.
# libogc-mod's CRT exports the legacy _start symbol, while the modern
# devkitPPC linker script names __app_start as its default entry. Select the
# actual libogc-mod CRT entry explicitly and force its archive member to link.
# The devkitPPC Wii linker script provides __bss_end; supply the legacy stack,
# interrupt-stack, GX register, and heap symbols expected by libogc-mod.
if ! grep -Fq -- '-Wl,-e,_start' "$WIILOVE_DIR/Makefile"; then
  cat >> "$WIILOVE_DIR/Makefile" <<'MAKE'
LDFLAGS += -Wl,-e,_start -Wl,-u,_start \
  -Wl,--defsym=__stack_end=__bss_end \
  -Wl,--defsym=__stack_addr=__bss_end+0x20000 \
  -Wl,--defsym=__intrstack_addr=__bss_end+0x24000 \
  -Wl,--defsym=__intrstack_end=__bss_end+0x20000 \
  -Wl,--defsym=__gxregs=0x817ff000 \
  -Wl,--defsym=__end__=__bss_end
MAKE
fi
grep -Fq -- '-Wl,-e,_start' "$WIILOVE_DIR/Makefile" || fail "missing libogc-mod CRT entry selection"
grep -Fq -- '-Wl,-u,_start' "$WIILOVE_DIR/Makefile" || fail "missing forced libogc-mod CRT startup object"
for symbol in __stack_addr __stack_end __intrstack_addr __intrstack_end __gxregs __end__; do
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

APP_DIR="$ROOT/dist/wii/apps/Gen1Recomp"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/data" "$APP_DIR/save"

# Dolphin otherwise treats some directly launched Wii homebrew DOLs as GameCube
# executables. Keep the canonical Wii-mode marker in the executable text.
python3 - "$DOL" <<'PY'
import pathlib, struct, sys
image = pathlib.Path(sys.argv[1]).read_bytes()
marker = bytes.fromhex("7c13fba6")
text_offsets = struct.unpack_from(">7I", image, 0x00)
text_sizes = struct.unpack_from(">7I", image, 0x90)
if not any(size and marker in image[offset:offset + size]
           for offset, size in zip(text_offsets, text_sizes)):
    raise SystemExit("Wii DOL text sections are missing Dolphin's Wii-mode marker (0x7c13fba6)")
print("Verified Dolphin Wii-mode marker inside a loaded DOL text section.")
PY

cp "$DOL" "$APP_DIR/boot.dol"
cp "$WIILOVE_DIR/game/icon.png" "$APP_DIR/icon.png"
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

printf '\nCreated development package:\n%s\n' "$ROOT/dist/gen1recomp-wii-homebrew-dev.zip"
printf 'This is a development build, not a verified release. Hardware testing is still required.\n'
