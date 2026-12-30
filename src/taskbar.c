/* Flashes the window's button on the taskbar, and its title bar, until the person comes back to it or it is
   told to stop. It does not bring the window to the front and makes no sound. */
#ifdef _WIN32
#include <windows.h>

static BOOL CALLBACK flash_own(HWND window, LPARAM flags) {
    /* IsWindowVisible looks at the desktop too, and says no on one without a screen. */
    if (!(GetWindowLongPtrW(window, GWL_STYLE) & WS_VISIBLE) || GetWindow(window, GW_OWNER) != NULL) return TRUE;
    FLASHWINFO how = { sizeof how, window, (DWORD)flags, 0, 0 };
    FlashWindowEx(&how);
    return FALSE;
}

/* Blood does not give out its window, but this runs in the thread that opened it. */
void kronidas_flash_taskbar(void) {
    EnumThreadWindows(GetCurrentThreadId(), flash_own, FLASHW_ALL | FLASHW_TIMERNOFG);
}

void kronidas_stop_flashing(void) {
    EnumThreadWindows(GetCurrentThreadId(), flash_own, FLASHW_STOP);
}
#endif
