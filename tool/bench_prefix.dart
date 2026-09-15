// 量一下 FTS5 的 prefix='2' 在 simple 分词器下值不值：索引体积 vs 前缀查询耗时。
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';

const _words = [
  '苹果',
  '香蕉',
  '今天天气不错',
  '数据库全文搜索',
  '中文分词与拼音检索',
  '清华大学',
  '北京大学',
  '自然语言处理',
  '机器学习',
  '深度学习',
  '移动应用开发',
  '性能优化',
  '增量索引',
  '倒排索引',
  '向量检索',
  '早上起来吃了早饭',
  '下午去公园散步',
  '晚上读了一本书',
  '周末和朋友吃饭',
  '这个季节的水果很甜',
  '写了一段代码',
  '修好了一个很久的 bug',
];

String randomBody(Random rng) =>
    List.generate(4, (_) => _words[rng.nextInt(_words.length)]).join('，');

({int bytes, Map<String, double> timings}) measure({
  required bool withPrefix,
  required Directory dir,
  required List<String> bodies,
}) {
  final file = p.join(dir.path, withPrefix ? 'with.db' : 'without.db');
  final db = sqlite3.open(file);
  db
    ..execute('PRAGMA journal_mode = OFF')
    ..execute('CREATE TABLE notes(id INTEGER PRIMARY KEY, body TEXT)')
    ..execute(
      "CREATE VIRTUAL TABLE fts USING fts5(body, tokenize='simple', "
      "content='notes', content_rowid='id'"
      "${withPrefix ? ", prefix='2'" : ''})",
    );

  final insert = db.prepare('INSERT INTO notes(body) VALUES (?)');
  db.execute('BEGIN');
  for (final body in bodies) {
    insert.execute([body]);
  }
  db.execute('COMMIT');
  insert.dispose();
  db.execute("INSERT INTO fts(fts) VALUES('rebuild')");

  final timings = <String, double>{};
  for (final query in ['苹果', 'pingguo', 'pg', 'sj']) {
    // 预热一次再计时，避免把页缓存冷启动算进去。
    db.select('SELECT count(*) FROM fts WHERE fts MATCH simple_query(?)', [
      query,
    ]);
    final sw = Stopwatch()..start();
    const runs = 50;
    for (var i = 0; i < runs; i++) {
      db.select('SELECT count(*) FROM fts WHERE fts MATCH simple_query(?)', [
        query,
      ]);
    }
    timings[query] = sw.elapsedMicroseconds / runs / 1000;
  }

  final bytes = File(file).lengthSync();
  db.close();
  return (bytes: bytes, timings: timings);
}

void main() {
  loadSimpleExtension();
  final dir = Directory.systemTemp.createTempSync('prefix_bench');
  final rng = Random(42);
  final bodies = List.generate(5000, (_) => randomBody(rng));

  final without = measure(withPrefix: false, dir: dir, bodies: bodies);
  final with2 = measure(withPrefix: true, dir: dir, bodies: bodies);

  String mb(int b) => '${(b / 1024 / 1024).toStringAsFixed(2)} MB';
  print('5000 行，每行 4 个词组\n');
  print('索引体积：');
  print('  不带 prefix : ${mb(without.bytes)}');
  print(
    '  prefix=\'2\'  : ${mb(with2.bytes)}  '
    '(+${((with2.bytes / without.bytes - 1) * 100).toStringAsFixed(1)}%)',
  );
  print('\n查询耗时（50 次平均，ms）：');
  print('  查询        不带 prefix   prefix=\'2\'');
  for (final q in without.timings.keys) {
    print(
      '  ${q.padRight(10)} ${without.timings[q]!.toStringAsFixed(3).padLeft(10)}'
      '${with2.timings[q]!.toStringAsFixed(3).padLeft(13)}',
    );
  }

  dir.deleteSync(recursive: true);
}
