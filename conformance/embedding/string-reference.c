// Independent test host for the pinned upstream VM, not MoonWren runtime code.
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "wren.h"

typedef union { size_t size; max_align_t alignment; } AllocationHeader;
static unsigned char allocationFill;

// Two fill values expose observations of unwritten upstream heap bytes. Such
// observations have no portable expected value and are reported separately.
static void* allocate(void* memory, size_t size, void* userData) {
  AllocationHeader* previous = memory ? ((AllocationHeader*)memory) - 1 : NULL;
  size_t oldSize = previous ? previous->size : 0;
  if (size == 0) { free(previous); return NULL; }
  AllocationHeader* next = realloc(previous, sizeof(AllocationHeader) + size);
  if (!next) abort();
  next->size = size;
  unsigned char* bytes = (unsigned char*)(next + 1);
  if (size > oldSize) memset(bytes + oldSize, allocationFill, size - oldSize);
  return bytes;
}

static void output(WrenVM* vm, const char* text) { fputs(text, stdout); }
static void error(WrenVM* vm, WrenErrorType type, const char* module, int line, const char* text) {
  fprintf(stderr, "%s:%d %s\n", module, line, text);
}

int main(int argc, char** argv) {
  if (argc == 2 && strcmp(argv[1], "--version") == 0) {
    puts("wren 0.4.0");
    return wrenGetVersionNumber() == 4000 ? 0 : 1;
  }
  if (argc != 2 && argc != 4) return 64;
  if (argc == 4 && strcmp(argv[2], "--allocation-fill") != 0) return 64;
  FILE* file = fopen(argv[1], "rb");
  if (!file) return 66;
  fseek(file, 0, SEEK_END);
  long length = ftell(file);
  rewind(file);
  if (length < 0) { fclose(file); return 74; }
  char* source = malloc((size_t)length + 1);
  if (!source) { fclose(file); return 71; }
  size_t count = fread(source, 1, (size_t)length, file);
  fclose(file);
  source[count] = 0;
  WrenConfiguration config;
  wrenInitConfiguration(&config);
  config.writeFn = output;
  config.errorFn = error;
  if (argc == 4) {
    allocationFill = (unsigned char)atoi(argv[3]);
    config.reallocateFn = allocate;
  }
  WrenVM* vm = wrenNewVM(&config);
  int result = wrenInterpret(vm, "main", source);
  wrenFreeVM(vm);
  free(source);
  return result == WREN_RESULT_SUCCESS ? 0 : result == WREN_RESULT_COMPILE_ERROR ? 65 : 70;
}
