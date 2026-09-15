// 量一下词典解压落盘和首次分词器构造的耗时。
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';

void main() {
  final sw = Stopwatch()..start();
  loadSimpleExtension();
  print('loadSimpleExtension: ${sw.elapsedMilliseconds} ms');

  final cold = Directory.systemTemp.createTempSync('jieba_bench');
  sw.reset();
  installJiebaDict(dir: cold.path);
  print('installJiebaDict (冷，解压 + 落盘): ${sw.elapsedMilliseconds} ms');

  sw.reset();
  installJiebaDict(dir: cold.path);
  print('installJiebaDict (热，命中戳): ${sw.elapsedMilliseconds} ms');

  final db = sqlite3.openInMemory();
  sw.reset();
  db.select("SELECT jieba_query('首次调用构造 cppjieba::Jieba')");
  print('首次 jieba_query (构造分词器): ${sw.elapsedMilliseconds} ms');

  sw.reset();
  for (var i = 0; i < 100; i++) {
    db.select("SELECT jieba_query('我来到北京清华大学')");
  }
  print('后续 jieba_query x100: ${sw.elapsedMilliseconds} ms');

  sw.reset();
  final second = sqlite3.openInMemory();
  second.select("SELECT jieba_query('第二条连接')");
  print('第二条连接首次 jieba_query: ${sw.elapsedMilliseconds} ms');

  sw.reset();
  for (var i = 0; i < 100; i++) {
    db.select("SELECT simple_query('zhongwen')");
  }
  print('simple_query x100: ${sw.elapsedMilliseconds} ms');

  db.close();
  second.close();
  cold.deleteSync(recursive: true);
}
