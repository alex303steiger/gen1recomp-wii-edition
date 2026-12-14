/*
 * Minimal original-Wii startup diagnostic for Gen1Recomp.
 *
 * This intentionally does not link WiiLOVE, LuaJIT, GRRLIB, audio, FAT, or
 * game code. Its video initialization follows the standard devkitPro/libogc
 * homebrew example sequence. No STM, IPC, controller, or other service calls
 * occur before VIDEO_Init().
 */

#include <gccore.h>
#include <ogc/consol.h>
#include <stdio.h>

int main(void)
{
	GXRModeObj *rmode;
	void *xfb;

	/* Keep this as the first subsystem operation in main(). */
	VIDEO_Init();

	/* Obtain the preferred mode and allocate an uncached framebuffer. */
	rmode = VIDEO_GetPreferredMode(NULL);
	if (rmode == NULL)
		return 1;

	xfb = MEM_K0_TO_K1(SYS_AllocateFramebuffer(rmode));
	if (xfb == NULL)
		return 2;

	/* Standard libogc console/video setup sequence. */
	console_init(
		xfb,
		20,
		20,
		rmode->fbWidth,
		rmode->xfbHeight,
		rmode->fbWidth * VI_DISPLAY_PIX_SZ
	);
	VIDEO_Configure(rmode);
	VIDEO_SetNextFramebuffer(xfb);
	VIDEO_SetBlack(FALSE);
	VIDEO_Flush();
	VIDEO_WaitVSync();
	if (rmode->viTVMode & VI_NON_INTERLACE)
		VIDEO_WaitVSync();

	printf("\x1b[2J");
	printf("GEN1RECOMP - WII STARTUP TEST\n");
	printf("==============================\n\n");
	printf("[PASS] libogc reached main()\n");
	printf("[PASS] VIDEO_Init() returned\n");
	printf("[PASS] framebuffer and text console initialized\n\n");
	printf("This diagnostic does NOT load:\n");
	printf(" - WiiLOVE / LuaJIT\n");
	printf(" - GRRLIB or game graphics\n");
	printf(" - audio, controller, or SD/FAT code\n\n");
	printf("If this text is visible, the native libogc\n");
	printf("startup and basic video path are working.\n\n");
	printf("Press and hold the console POWER button\n");
	printf("to turn off this diagnostic.");

	for (;;) {
		VIDEO_WaitVSync();
	}

	return 0;
}
