// Everything the Dart side binds to with @Native must be in the dynamic
// library's export table.
//
// simple declares `extern "C" int sqlite3_simple_init(...)` in
// simple_tokenizer.h, so the symbol already has C linkage. What it does not
// have is an export attribute: the upstream CMake build relied on
// CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS, which has no equivalent under
// native_toolchain_c. This shim re-exports it explicitly, and does the same
// for the embedded jieba dictionary accessor.

#include "sqlite3ext.h"

#ifdef USE_JIEBA
#include <string>
namespace simple_tokenizer {
extern std::string jieba_dict_path;
}
#endif

#if defined(_WIN32)
#define SQLITE3_SIMPLE_EXPORT __declspec(dllexport)
#else
#define SQLITE3_SIMPLE_EXPORT __attribute__((visibility("default"), used))
#endif

extern "C" int sqlite3_simple_init(sqlite3 *db, char **pzErrMsg, const sqlite3_api_routines *pApi);

// Emitted by tool/generate_embedded.dart.
extern "C" const unsigned char sqlite3_simple_jieba_archive[];
extern "C" const unsigned long sqlite3_simple_jieba_archive_size;

extern "C" {

/// `sqlite3_auto_extension` entry point, re-exported under the name the Dart
/// bindings look up.
SQLITE3_SIMPLE_EXPORT int sqlite3_simple_entry(sqlite3 *db, char **pzErrMsg,
                                               const sqlite3_api_routines *pApi) {
  return sqlite3_simple_init(db, pzErrMsg, pApi);
}

/// The zlib-compressed cppjieba dictionary archive built into this library.
///
/// Layout (all integers little-endian u32):
///   u32 count
///   count * { u32 nameLen, nameLen bytes, u32 dataLen, dataLen bytes }
/// where each entry's payload is a standalone zlib stream.
///
/// Split into pointer and size so the Dart side needs no allocator just to
/// receive an out-parameter.
SQLITE3_SIMPLE_EXPORT const unsigned char *sqlite3_simple_jieba_blob(void) {
  return sqlite3_simple_jieba_archive;
}

SQLITE3_SIMPLE_EXPORT unsigned long sqlite3_simple_jieba_blob_size(void) {
  return sqlite3_simple_jieba_archive_size;
}

/// Points the tokenizer at a directory of cppjieba dictionaries, the same way
/// the `jieba_dict()` SQL function does — including appending the platform
/// path separator when it is missing.
///
/// This exists so callers do not have to run a statement on every connection:
/// `jieba_dict_path` is one process-wide global, and the `cppjieba::Jieba`
/// instance built from it is a function-local static, so a single call covers
/// every connection and every isolate in the process. It must happen before
/// the first `jieba_query()`, which is what constructs the segmenter.
///
/// Returns 1 on success, 0 when [path] is null or empty.
SQLITE3_SIMPLE_EXPORT int sqlite3_simple_set_jieba_dict_path(const char *path) {
#ifdef USE_JIEBA
  if (path == 0 || path[0] == '\0') return 0;

  std::string dir(path);
#if defined(_WIN32)
  const char sep = '\\';
#else
  const char sep = '/';
#endif
  if (dir[dir.size() - 1] != sep) dir += sep;

  simple_tokenizer::jieba_dict_path = dir;
  return 1;
#else
  (void)path;
  return 0;
#endif
}

}  // extern "C"
