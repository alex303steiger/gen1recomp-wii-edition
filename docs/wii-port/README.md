# Wii port status and architecture

This branch is the Wii homebrew port workstream for Gen1Recomp. It targets the
original Wii and Homebrew Channel, with user-supplied supported ROMs only.
No ROM, generated game cache or copyrighted game asset is included.

## Runtime facts

Gen1Recomp is written for native LÖVE 11.5 and depends on more than the basic
drawing and audio subset common to small Lua game frameworks. WiiLÖVE is a
separate LuaJIT-based Wii framework. Its API is inspired by LÖVE but its
functions are implemented from scratch; it is not a drop-in LÖVE 11.5 runtime.

The initial Wii integration in this branch is deliberately narrow:
- identify WiiLÖVE as the Wii platform;
- alias the existing image-loader name to WiiLÖVE's texture loader;
- translate Wii Remote, Nunchuk C/Z and Classic Controller digital input
  into the engine's existing keyboard callback path;
- route the Wii Remote HOME event through the application's orderly quit path;
- normalize LÖVE's 0–1 color channels to WiiLÖVE's 0–255 GRRLIB channels; and
- extend WiiLÖVE's filesystem API for file metadata, directory enumeration,
  directory creation, deletion, save paths and binary-safe writes.

This does not yet make Gen1Recomp boot or play on Wii.

The branch now includes a pinned WiiLÖVE build script at `wii/build.sh` and
tracked runtime patches under `wii/patches/`. The patches add the filesystem
operations needed by the ROM importer and save cache, including directory
enumeration and binary-safe writes. The build script supplies the legacy
libogc-mod stack, interrupt-stack, GX-register and heap symbols via linker
definitions; it does not mix the incompatible stock libogc CRT into the link.
CI checks that the patches apply to the pinned upstream source, validates the
linker configuration and Lua entrypoints, checks build-script syntax, and runs
the controller/platform adapter tests. These checks do **not** constitute a
PowerPC build or Wii hardware test.

## Blocking compatibility work

A complete port still needs tested implementations or replacements for:

1. **Graphics:** LÖVE canvases/render targets, shaders, blend/scissor state,
   image data, pixel formats, transforms and the multi-pass renderer. WiiLÖVE
   uses GRRLIB/GX and does not provide the canvas and GLSL shader APIs used by
   Gen1Recomp.
2. **Audio:** Gen1Recomp's ChipAudio uses LÖVE SoundData and QueueableSource
   semantics, streaming PCM and worker channels. WiiLÖVE's source API is
   file-based and does not implement that queue/data/thread interface.
3. **Filesystem/import:** the tracked runtime patch covers basic save/data
   reads and writes, metadata, directory listing/creation and deletion. Cache
   mounting/overlays, streaming file handles, SHA-1 and compression/decompression
   still need verified Wii implementations on FAT-backed SD/USB storage.
4. **Lua runtime:** verify all LuaJIT FFI declarations and libraries on the
   Wii PowerPC build; replace unavailable native modules.
5. **Input/system:** add lifecycle handling, HOME exit behavior, tested
   Nunchuk/Classic support and, where possible, GameCube controller mapping.
6. **Memory/performance:** profile the Wii memory budget, cache footprint,
   decoded graphics/audio and steady-state frame/audio workloads.

## Public release gates

Do not tag a public Wii release until all of these pass:

- reproducible devkitPPC build and a real boot.dol;
- Homebrew Channel metadata and icon package;
- ROM SHA-1 verification and complete first-run import to writable SD/USB;
- second launch uses generated cache without requiring the ROM again;
- playable overworld, menus, battles, audio and save/load;
- Wii Remote and extension input;
- real tests on original Wii hardware, with logs and documented results.

A DOL that only opens a Lua shell or shows a placeholder screen is not a
Gen1Recomp port and must not be labelled as a release.
