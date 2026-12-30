/* Flashes the window's button on the taskbar, and its title bar, until the person comes back to it. It does not
   bring the window to the front and makes no sound. */
#ifdef _WIN32
#include <windows.h>

static BOOL CALLBACK flash_own(HWND window, LPARAM unused) {
    (void)unused;
    /* IsWindowVisible looks at the desktop too, and says no on one without a screen. */
    if (!(GetWindowLongPtrW(window, GWL_STYLE) & WS_VISIBLE) || GetWindow(window, GW_OWNER) != NULL) return TRUE;
    FLASHWINFO how = { sizeof how, window, FLASHW_ALL | FLASHW_TIMERNOFG, 0, 0 };
    FlashWindowEx(&how);
    return FALSE;
}

/* Blood does not give out its window, but this runs in the thread that opened it. */
void kronidas_flash_taskbar(void) {
    EnumThreadWindows(GetCurrentThreadId(), flash_own, 0);
}
#endif
