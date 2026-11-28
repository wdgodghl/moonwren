#include <stdio.h>
#include "wren.h"

static void output(WrenVM* vm, const char* text) { fputs(text, stdout); }
static void error(WrenVM* vm, WrenErrorType type, const char* module,
                  int line, const char* text) {
  fprintf(stderr, "%s:%d %s\n", module ? module : "host", line, text);
}

// A reference-only host for the pinned upstream VM, never linked into MoonWren.
int main(int argc, char** argv) {
  if (argc < 2 || wrenGetVersionNumber() != 4000) return 99;
  char source[8192];
  size_t n = fread(source, 1, sizeof(source) - 1, stdin);
  if (n == sizeof(source) - 1) return 98;
  source[n] = 0;
  WrenConfiguration config;
  wrenInitConfiguration(&config);
  config.writeFn = output;
  config.errorFn = error;
  WrenVM* vm = wrenNewVM(&config);
  int result = wrenInterpret(vm, "main", source);
  if (result) { wrenFreeVM(vm); return result; }
  wrenEnsureSlots(vm, 2);
  if (argc > 2) {
    wrenGetVariable(vm, "main", argv[2], 0);
    WrenHandle* call = wrenMakeCallHandle(vm, "call()");
    result = wrenCall(vm, call);
    wrenReleaseHandle(vm, call);
    if (result) { wrenFreeVM(vm); return result; }
    wrenEnsureSlots(vm, 2);
  }
  puts("HOST");
  wrenGetVariable(vm, "main", argv[1], 0);
  wrenSetSlotDouble(vm, 1, 42);
  WrenHandle* transfer = wrenMakeCallHandle(vm, "transfer(_)");
  result = wrenCall(vm, transfer);
  wrenReleaseHandle(vm, transfer);
  wrenFreeVM(vm);
  return result;
}
