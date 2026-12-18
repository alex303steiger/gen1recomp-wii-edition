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
  The C++ side uploads an ImageData, so love.image.newImageData must exist on
  the card. Path-based newImage already works today (love.lua maps it to the
  Texture constructor). Ask for the Lua ImageData layer if it is not shipped.

REPOSITORY FINDING - NEEDS A DECISION
  At current HEAD 22e5feb, wii/patches holds only 0001, 0002, 0003. Patch 0004
  (wiilove wiimote string button keys) is gone from both that directory and
  the PATCHES array in build.sh, even though the Wii Remote fix it carried was
  confirmed working on your console. A fresh build from this branch will not
  apply it. Either restore 0004 or confirm the new native bootstrap made it
  unnecessary before trusting a rebuild.
