/*
 * Minimal original-Wii startup diagnostic for Gen1Recomp.
 *
 * This intentionally does not link WiiLOVE, LuaJIT, GRRLIB, audio, FAT, or
 * game code. A visible message proves that the libogc CRT reached main() and
 * that libogc's low-level video console can initialize on the target Wii.
 */

#include <gccore.h>
#include <ogc/consol.h>
#include <ogc/system.h>
#include <stdio.h>

int main(void)
{
	GXRModeObj *rmode;
	void *xfb_physical;
	void *xfb;

	VIDEO_Init();
	rmode = VIDEO_GetPreferredMode(NULL);
	xfb_physical = SYS_AllocateFramebuffer(rmode);
	if (xfb_physical == NULL)
		return 1;

	xfb = MEM_K0_TO_K1(xfb_physical);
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
	printf(" - audio or Wii Remote code\n");
	printf(" - SD/FAT filesystem code\n\n");
	printf("If this screen stays visible, the Wii's\n");
	printf("native startup and basic video path work.\n\n");
	printf("Press and hold the console POWER button\n");
	printf("to turn off this diagnostic.");

	for (;;) {
		VIDEO_WaitVSync();
	}

	return 0;
}
