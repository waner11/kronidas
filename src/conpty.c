/* Picks the Windows console. Linking conpty.lib makes Blood's pty ask conpty.dll, Microsoft's newer
   console, for the functions it would otherwise take from kernel32.dll. That file is loaded at the
   first call, here, and only from Kronidas's own folder. Without it, Windows' own console is used. */
#ifdef _WIN32
#include <windows.h>
#include <delayimp.h>

static FARPROC WINAPI pick_console(unsigned event, PDelayLoadInfo info) {
    if (event != dliNotePreLoadLibrary || lstrcmpiA(info->szDll, "conpty.dll") != 0) return NULL;
    HMODULE console = LoadLibraryExW(L"conpty.dll", NULL, LOAD_LIBRARY_SEARCH_APPLICATION_DIR);
    if (console == NULL) console = GetModuleHandleW(L"kernel32.dll");
    return (FARPROC)console;
}

const PfnDliHook __pfnDliNotifyHook2 = pick_console;
#endif
