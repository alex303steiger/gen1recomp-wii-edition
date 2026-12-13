# Wii build workstream

The Wii target uses the archived WiiLÖVE LuaJIT runtime as its starting point.
Gen1Recomp is not yet a drop-in WiiLÖVE game: this branch carries a runtime
filesystem extension because the upstream runtime only exposes a small
subset of the LÖVE filesystem API.

## Build

Run from the devkitPro MSYS2 terminal after installing the WiiLÖVE dependency
packages listed in the runtime's README:

```bash
bash wii/build.sh
```

The script pins WiiLÖVE to commit
`6b1d7e73959ef11fa8fc0df2e878ff8576acb0f3`, applies the tracked patches,
selects libogc-mod's actual `_start` CRT entry (the archived runtime predates
the modern `__app_start` name), adds the legacy linker memory symbols without
mixing in a second libogc CRT, verifies that the ELF entry address equals
`_start`, builds the runtime DOL, and packages the Gen1Recomp Lua source/data
under `dist/wii/apps/Gen1Recomp`.

The generated ZIP is explicitly a development artifact. It is not a release
candidate and must not be distributed as a working port until the renderer,
audio, ROM import/cache, persistence and controller paths have been integrated
and tested on an original Wii.

## Runtime patch

`patches/0001-wiilove-filesystem-api.patch` adds the filesystem calls required
by Gen1Recomp's importer and save/cache code: metadata, directory listing,
directory creation, removal, save/source paths and binary-safe writes.
The source-check workflow verifies that all patches apply to the pinned
upstream WiiLÖVE source. The build script keeps the custom `libogc-mod`
archive set (including WiiLÖVE's modified APIs and AESND implementation). It defines the legacy
stack, interrupt-stack, GX-register and heap symbols from the devkitPPC Wii
linker layout on the final link command. It explicitly selects and forces the
legacy CRT's `_start` symbol because the current devkitPPC linker script's
default `__app_start` symbol is not exported by this archived libogc-mod CRT.
The build refuses to package an ELF unless its entry address matches `_start`.
It deliberately does not append the stock `libogc.a`, because that archive
contributes a second CRT and newlib syscall implementation which conflict with
`libogc-mod`. Source checks do not claim a native PowerPC compile or Wii
hardware test.

## Startup diagnostics

The debug DOL initializes a libogc on-screen console before attempting to mount
the SD card. It displays a checkpoint at application entry, reports FAT mount
failure visibly, and then displays progress through app-directory setup, LuaJIT
startup and WiiLÖVE module initialization. It also writes flushed checkpoints
to `sd:/apps/Gen1Recomp/startup.log` after FAT is mounted. This distinguishes
a failure before `main()`, an SD mount failure, and a later runtime failure;
an absent log alone cannot make that distinction. C++ exceptions are shown on
screen and written to the log. The filesystem falls back to the actual Homebrew
Channel install directory `sd:/apps/Gen1Recomp` when a launcher omits a usable
`argv[0]`; it no longer defaults to WiiLÖVE's unrelated `sd:/wiilove`
development path.
