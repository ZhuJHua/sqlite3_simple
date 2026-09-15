import 'package:sqlite3/sqlite3.dart';

import 'bindings.dart';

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
  void loadSimpleExtension() {
    ensureExtensionLoaded(SqliteExtension(simpleInitAddress()));
  }
}

var _loaded = false;

/// [Sqlite3SimpleEx.loadSimpleExtension] on the default [sqlite3] instance,
/// executed at most once.
void loadSimpleExtension() {
  if (_loaded) return;
  sqlite3.loadSimpleExtension();
  _loaded = true;
}
