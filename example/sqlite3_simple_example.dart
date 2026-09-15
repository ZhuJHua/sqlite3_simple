// ignore_for_file: avoid_print

// A pure Dart walkthrough: `dart run example/sqlite3_simple_example.dart`
//
// The Flutter app in this directory shows the same features in a UI, plus the
// drift and sqflite_common_ffi integrations.

import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';

void main() {
  // Registers the tokenizer process-wide and unpacks the embedded cppjieba
  // dictionary, which jieba_query() needs on disk. Both must happen before the
  // connections you want to use them with. Applications should pass a
  // persistent jiebaDictDir instead of letting it default to the temp
  // directory.
  loadSimpleExtension(jiebaDictDir: defaultJiebaDictDir());

  final db = sqlite3.openInMemory();

  // The first jieba call builds the segmenter (~115 ms); warm it up outside
  // the hot path. Later connections reuse it — it is one per process.
  db.select("SELECT jieba_query('结巴分词初始化')");

  db
    ..execute('CREATE TABLE notes(id INTEGER PRIMARY KEY, body TEXT)')
    ..execute(
      "CREATE VIRTUAL TABLE fts USING fts5(body, tokenize='simple', "
      "content='notes', content_rowid='id')",
    );

  for (final body in ['我来到北京清华大学', '中文分词与拼音检索', '全文搜索引擎', 'Flutter 与 SQLite']) {
    db.execute('INSERT INTO notes(body) VALUES (?)', [body]);
  }
  db.execute("INSERT INTO fts(fts) VALUES('rebuild')");

  void show(String label, String sql, String query) {
    final rows = db.select(sql, [query]);
    print(
      '$label ${"'$query'".padRight(14)} -> '
      '${rows.map((r) => r.values.first).join(' | ')}',
    );
  }

  const match = 'SELECT body FROM fts WHERE fts MATCH ';
  show('汉字  ', '${match}simple_query(?)', '中文');
  show('全拼  ', '${match}simple_query(?)', 'zhongwen');
  show('首字母', '${match}simple_query(?)', 'zwfc');
  show('结巴  ', '${match}jieba_query(?)', '清华大学');

  final highlighted = db.select(
    'SELECT simple_highlight(fts, 0, ?, ?) AS h FROM fts '
    'WHERE fts MATCH simple_query(?)',
    ['[', ']', 'zhongwen'],
  );
  print('高亮   ${highlighted.map((r) => r['h']).join(' | ')}');

  db.close();
}
