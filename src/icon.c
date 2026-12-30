/* Puts the logo in the program, for its file, and on its window, for the title bar and the taskbar. */
#ifdef _WIN32
#include <windows.h>

/* Blood does not let a package hand a .res to the linker, so this asks for it. It is in assets/. */
#pragma comment(linker, "/defaultlib:kronidas.res")

static HICON logo(int width, int height) {
    return LoadImageW(GetModuleHandleW(NULL), MAKEINTRESOURCEW(1), IMAGE_ICON, width, height, LR_SHARED);
}

static BOOL CALLBACK mark(HWND window, LPARAM unused) {
    (void)unused;
    UINT dpi = GetDpiForWindow(window);
    SendMessageW(window, WM_SETICON, ICON_BIG, (LPARAM)logo(GetSystemMetricsForDpi(SM_CXICON, dpi), GetSystemMetricsForDpi(SM_CYICON, dpi)));
    SendMessageW(window, WM_SETICON, ICON_SMALL, (LPARAM)logo(GetSystemMetricsForDpi(SM_CXSMICON, dpi), GetSystemMetricsForDpi(SM_CYSMICON, dpi)));
    return TRUE;
}

/* Blood gives its window no icon and does not give the window out, but this runs in the thread that opened it. */
void kronidas_set_icon(void) {
    EnumThreadWindows(GetCurrentThreadId(), mark, 0);
}
#endif
