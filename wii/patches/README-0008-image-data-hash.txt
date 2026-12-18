GEN1RECOMP WII - IMAGE DATA AND IMPORT HASH SUPPORT
====================================================

PATCH ORDER
  0008-wiilove-image-data-and-hash.patch is applied immediately after
  0007-wiilove-texture-upload.patch by wii/build.sh. Both patches target the
  pinned WiiLOVE commit 6b1d7e73959ef11fa8fc0df2e878ff8576acb0f3.

WHAT THIS ADDS
  - love.image.newImageData(width, height[, rgbaBytes]) with RGBA pixel
    storage in LuaJIT FFI memory.
  - ImageData:getWidth/getHeight/getDimensions/getString/getPixel/setPixel,
    mapPixel, and PNG encode("png").
  - Native PNG encoding through the encoder introduced in 0007, so
    love.graphics.newImage(ImageData) follows the existing GRRLIB PNG decode
    path and its GX texture tiling.
  - love.data.hash("sha1"|"sha256", bytes), returning raw digest bytes, and
    love.data.encode("string", "hex", digest), returning lowercase hex.

ROM IMPORTER BEHAVIOR
  - The current RomImporter uses love.data SHA-1 and SHA-256, and its
    ImageWriter uses love.image.newImageData, pixel access, mapPixel and PNG
    encoding. These are the missing API pieces supplied here.
  - WiiLÖVE does not have love.thread. The current importer explicitly falls
    back to its main-thread coroutine path when newThread is unavailable.
    This patch intentionally does not fake a thread/channel API.
  - The inspected import path does not call love.sound. Audio playback uses
    WiiLÖVE's existing love.audio API; no dummy love.sound module is added.

LIMITS THAT ARE INTENTIONAL
  - One ImageData allocation is capped at 4 MiB to protect Wii memory.
  - PNG is the only ImageData encoding format implemented here.
  - Programmable shaders are not implemented by this GRRLIB runtime. WiiCompat
    leaves newShader/newMesh absent and makes setShader a logged no-op for
    unsupported effects; renderers must use their existing no-shader fallback.
  - Line width is backed by GRRLIB's native setLineWidth/getLineWidth.
    LOVE line style maps to GRRLIB's global anti-alias switch. The only
    representable line join is miter; other requests are rejected explicitly.
  - push("all") restores the state WiiLÖVE actually exposes (color,
    background, line width, anti-aliasing, point size, deflicker, scissor,
    font); the native push/pop remains responsible for the transform matrix.

VALIDATION
  - SHA-1 and SHA-256 implementation host-compiled with -Wall -Wextra -Werror.
  - Known digest vectors passed for empty input, "abc", and the quick-brown-fox
    test string for both algorithms.
  - Patch syntax and insertion contexts checked against matching pinned-source
    context fixtures.
  - This environment does not have devkitPPC / devkitPro. No WiiLÖVE binary or
    DOL has been linked, and no physical Wii test has been performed.
V4 ARCHIVE HASH CORRECTION
  The previously supplied gen1recomp-wiicompat-v4.zip passed ZIP CRC testing.
  Its embedded WiiCompat.lua is 11,032 bytes and hashes to:
  1cedae35703b6c6b5f34c010307a0c62f928fcc43cf22ff3cfe2ae99f0cde136
  The older instruction's ...3cfe2ad99... value was a transcription typo.
