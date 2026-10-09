import 'package:sqlite3/sqlite3.dart';

import 'bindings.dart';
import 'jieba_dict.dart';

/// Registers the `simple` FTS5 tokenizer and its SQL functions.
extension Sqlite3SimpleEx on Sqlite3 {
  /// Makes `tokenize='simple'`, `simple_query()`, `simple_highlight()`,
  /// `pinyin_dict()` — and, unless the package was built with `jieba: false`,
  /// `jieba_query()` and `jieba_dict()` — available on every connection opened
  /// from here on.
  ///
  /// This goes through `sqlite3_auto_extension`, which is **process-level**
  /// state, so it must run *before* the first connection you intend to use it
  /// with — including connections opened on other isolates, which see the same
  /// registration. Calling it more than once is harmless.
  ///
  /// Pass [jiebaDictDir] to also install the embedded cppjieba dictionary,
  /// which `jieba_query()` needs; see [installJiebaDict] for what that costs
  /// and why the directory should be a persistent one. Without it, the first
  /// `jieba_query()` aborts the process — cppjieba reacts to a missing
  /// dictionary with a hard check, not an error code.
  void loadSimpleExtension({String? jiebaDictDir}) {
    ensureExtensionLoaded(SqliteExtension(simpleInitAddress()));
    if (jiebaDictDir != null) installJiebaDict(dir: jiebaDictDir);
  }
}

var _loaded = false;

/// [Sqlite3SimpleEx.loadSimpleExtension] on the default [sqlite3] instance,
/// executed at most once.
///
/// [jiebaDictDir] is honoured on every call, so a later call can install the
/// dictionary even though the extension was already registered.
void loadSimpleExtension({String? jiebaDictDir}) {
  if (!_loaded) {
    sqlite3.loadSimpleExtension();
    _loaded = true;
  }
  if (jiebaDictDir != null) installJiebaDict(dir: jiebaDictDir);
}

/// Registers the `simple` tokenizer and the FTS5 auxiliary functions on [db].
///
/// [loadSimpleExtension] normally covers every connection, but auto extensions
/// run inside `sqlite3_open` — before `PRAGMA key` on a SQLCipher or
/// SQLite3MultipleCiphers database. The schema cannot be read yet and the FTS5
/// API is only reachable through SQL, so the tokenizer part is skipped on such
/// connections (the SQL functions are not affected). Call this once per
/// connection right after `PRAGMA key`:
///
/// ```dart
/// final db = sqlite3.open(path);
/// db.execute("PRAGMA key = \"x'...'\"");
/// registerSimpleTokenizer(db);
/// ```
///
/// Calling it on a connection that already has the tokenizer is harmless.
/// Throws a [SqliteException] when the registration fails, or when
/// [loadSimpleExtension] has not run in this process.
void registerSimpleTokenizer(Database db) {
  final rc = registerTokenizer(db.handle.cast());
  if (rc != 0) {
    throw SqliteException(
      extendedResultCode: rc,
      message: rc == 21
          ? 'loadSimpleExtension() must run before registerSimpleTokenizer()'
          : 'Could not register the simple tokenizer',
    );
  }
}
