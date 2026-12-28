/* A window program starts with no console, so this attaches to the one Trama was started from. Only
   when there is no standard output: attaching over a pipe or a file sends the text to the screen. */
#ifdef _WIN32
#include <windows.h>

int trama_use_parent_console(void) {
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (out != NULL && out != INVALID_HANDLE_VALUE) return 0;
    return AttachConsole(ATTACH_PARENT_PROCESS);
}
#endif
