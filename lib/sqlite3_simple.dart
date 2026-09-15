/// SQLite Chinese and pinyin full-text search, backed by the
/// [simple](https://github.com/wangfenjin/simple) FTS5 extension.
///
/// The native extension is compiled from source by this package's build hook
/// and bundled as a code asset — there is nothing to install per platform, and
/// no Flutter dependency.
///
/// ```dart
/// import 'package:sqlite3/sqlite3.dart';
/// import 'package:sqlite3_simple/sqlite3_simple.dart';
///
/// loadSimpleExtension();
/// final db = sqlite3.openInMemory();
/// db.execute("CREATE VIRTUAL TABLE t USING fts5(body, tokenize='simple')");
/// ```
///
/// `jieba_query()` additionally needs the dictionary on disk; see
/// [saveJiebaDict].
library;

export 'src/common/jieba_dict_type.dart';
export 'src/jieba_dict.dart';
export 'src/loader.dart';
