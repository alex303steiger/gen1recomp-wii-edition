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
`6b1d7e73959ef11fa8fc0df2e878ff8576acb0f3`, applies the tracked patch, builds
the runtime DOL, and packages the Gen1Recomp Lua source/data under
`dist/wii/apps/Gen1Recomp`.

The generated ZIP is explicitly a development artifact. It is not a release
candidate and must not be distributed as a working port until the renderer,
audio, ROM import/cache, persistence and controller paths have been integrated
and tested on an original Wii.

## Runtime patch

`patches/0001-wiilove-filesystem-api.patch` adds the filesystem calls required
by Gen1Recomp's importer and save/cache code: metadata, directory listing,
directory creation, removal, save/source paths and binary-safe writes.
The source-check workflow verifies that all patches apply to the pinned
upstream WiiLÖVE source. The build script links the custom `libogc-mod` archive first (for WiiLÖVE's
modified APIs), then appends the standard devkitPro `libogc.a` archive to
provide CRT entry-point and linker-script symbols missing from the archived
custom package. The custom AESND archive remains selected for
WiiLÖVE's `AESND_AllocateVoice` API. A native PowerPC compile is a separate validation
step and is not claimed by the source-check workflow.
