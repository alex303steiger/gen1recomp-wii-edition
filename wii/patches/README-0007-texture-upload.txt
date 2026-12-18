GEN1RECOMP WII - TEXTURE UPLOAD PATCH (build-side work)
=======================================================

WHAT THIS ADDS
  love.graphics.newTexture / newImage now accept BOTH a file path and an
  ImageData table, so the game's tile recolouring can become a real texture.

WHY IT IS DONE THIS WAY
  A GRRLIB texture's pixel buffer must be GX-tiled (4x4 blocks, AR then GB), and
  getting that swizzle subtly wrong produces garbage with no error. GRRLIB
  already has a tested PNG decoder that does the tiling, so this patch encodes
  the ImageData to PNG and calls GRRLIB_LoadTexturePNG. zlib is already linked.

WHAT IS IN THE ZIP
  0007-wiilove-texture-upload.patch   applies to pinned WiiLOVE 6b1d7e7
  0001-repo-add-0007.patch            adds it to wii/patches and build.sh

HOW TO APPLY
  cd <repo>
  git apply .\0001-repo-add-0007.patch
  git diff --stat
  git add wii/build.sh wii/patches/0007-wiilove-texture-upload.patch
  git commit -m "wii: texture upload from ImageData via PNG + GRRLIB"
  git push origin wii-port/bringup

  Then in devkitPro MSYS2:
  bash wii/build.sh

VERIFIED HERE
  - 0007 applies CLEAN to a fresh checkout of pinned WiiLÖVE 6b1d7e7
  - 0001-repo-add-0007 applies CLEAN to a fresh clone of wii-port/bringup
  - bash -n wii/build.sh passes after applying
  - texture.cpp, love.cpp and png_encode.cpp each syntax-check with 0 errors
    against the real devkitPPC headers (libogc-mod, grrlib-mod, LuaJIT,
    audiogc, freetype) taken from the project's own htv-dkp-libs packages
  - the PNG encoder is host-compiled and unit-tested: output decoded by an
    independent parser, CRCs valid, all pixels exact, 8x8 and 3x2 cases

NOT VERIFIED
  - no link and no run: there is no devkitPPC toolchain here, so this has never
    been compiled into a DOL
  - nothing on the Wii

PREREQUISITE
  0008-wiilove-image-data-and-hash.patch (applied immediately after 0007) now
  provides love.image.newImageData, ImageData pixel access/PNG encoding, and
  the love.data hash/hex services used by Gen1Recomp's importer.

WIIMOTE BUTTON-KEY COMPATIBILITY
  The standalone 0004 patch is not in the runtime patch series. Its two
  std::map key-type corrections are applied directly by wii/build.sh after
  the upstream patches: buttonMap and classicButtonMap use std::string keys.
  The Wii CI source check verifies both substitutions are present.
