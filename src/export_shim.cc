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

// sqlite3_api is defined by SQLITE_EXTENSION_INIT1 in simple/entry.cc and set
// by every call of sqlite3_simple_init. The routines table is one process-wide
// object inside the SQLite library, so the pointer stays valid for every later
// connection.
SQLITE_EXTENSION_INIT3

extern "C" {

/// `sqlite3_auto_extension` entry point, re-exported under the name the Dart
/// bindings look up.
///
/// Auto extensions run inside `sqlite3_open_v2`, before the caller can issue
/// `PRAGMA key`. On an encrypted database (SQLCipher, SQLite3MultipleCiphers)
/// the schema is unreadable at that point, and the FTS5 API is only reachable
/// through `SELECT fts5(?1)`, so the tokenizer registration fails with
/// SQLITE_NOTADB. That is not an error of this extension: the SQL functions
/// are already in place, and the tokenizer is registered later through
/// `sqlite3_simple_register_tokenizer` once the connection is keyed. Any other
/// failure still aborts the open.
///
/// Returning SQLITE_OK is not enough on its own: the failed prepare left
/// SQLITE_NOTADB on the handle, and `sqlite3_open_v2` checks
/// `sqlite3_errcode()` after running the auto extensions. A pragma that needs
/// no schema succeeds on the unkeyed connection and resets that state.
SQLITE3_SIMPLE_EXPORT int sqlite3_simple_entry(sqlite3 *db, char **pzErrMsg,
                                               const sqlite3_api_routines *pApi) {
  int rc = sqlite3_simple_init(db, pzErrMsg, pApi);
  if (rc != SQLITE_NOTADB) return rc;
  return sqlite3_exec(db, "PRAGMA busy_timeout", 0, 0, 0);
}

/// Registers the `simple` tokenizer (and the FTS5 auxiliary functions) on an
/// already open connection. Needed when the auto extension ran before the
/// database could be read, i.e. after `PRAGMA key` on an encrypted database.
///
/// Re-registering the SQL functions on the way is harmless:
/// `sqlite3_create_function` replaces an existing definition.
///
/// Returns SQLITE_MISUSE when `sqlite3_simple_entry` has never run in this
/// process, otherwise the SQLite result code of the registration.
SQLITE3_SIMPLE_EXPORT int sqlite3_simple_register_tokenizer(sqlite3 *db) {
  if (sqlite3_api == 0) return SQLITE_MISUSE;
  return sqlite3_simple_init(db, 0, sqlite3_api);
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
