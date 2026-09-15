import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';

import '../../db_manager.dart';
import '../pinyin_dict.dart';
import 'sqlite3_dao.dart';

final class Sqlite3DbManager extends DbManager<Sqlite3Dao, Database>
    with PinyinDictSaver, Sqlite3Fts5Creator {
  @override
  late final Sqlite3Dao dao;

  @override
  Future<void> init() async {
    final docDir = await getApplicationDocumentsDirectory();
    final jiebaDictPath = join(
      docDir.path,
      "sqlite3_simple_example/jieba_dict",
    );
    // 词典内嵌在原生库里，jiebaDictDir 负责解压落盘并把路径写进原生全局，
    // 所以不需要在每条连接上执行 SELECT jieba_dict(...)。目录里有戳就跳过解压。
    sqlite3.loadSimpleExtension(jiebaDictDir: jiebaDictPath);
    if (kDebugMode) print("结巴分词字典路径：$jiebaDictPath");

    final db = sqlite3.openInMemory();
    dao = Sqlite3Dao(db);

    final init = db.select("SELECT jieba_query('Jieba分词初始化（提前加载避免后续等待）')");
    if (kDebugMode) print(init);

    final version = db.select("PRAGMA user_version").first['user_version'];
    if (version == 0) {
      await createMainAndFts5(db);
      db.execute("PRAGMA user_version = 1");
    }
  }

  @override
  Future<void> close() async => dao.db.close();
}
