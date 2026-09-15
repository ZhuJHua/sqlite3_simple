import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';

import '../../../utils/zero_width.dart';
import '../../main_table_dao.dart';
import '../../main_table_row.dart';
import '../../db_manager.dart';
import '../pinyin_dict.dart';
import 'expression/custom.dart';
import 'database.dart';
import 'expression/fts5_insert_statement.dart';

class DriftDbManager extends DbManager<DriftDao, AppDatabase>
    with PinyinDictSaver {
  @override
  late final DriftDao dao;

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

    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    dao = DriftDao(db);

    final init = await db.selectExpressions([
      JiebaQuery("Jieba分词初始化（提前加载避免后续等待）"),
    ]).getSingle();
    if (kDebugMode) print(init.rawData.data);
  }

  /// 不需要手动调用，见 [AppDatabase.buildFts5Triggers]
  @override
  @Deprecated("不需要手动调用")
  Future<void> createMainAndFts5(AppDatabase db) async {
    throw UnimplementedError();
  }

  @override
  Future<void> close() => dao.db.close();
}

class DriftDao extends MainTableDaoBase<AppDatabase> {
  DriftDao(super.db);

  $MainTable get mainTable => db.main;

  T1 get fts5Table => db.t1;

  @override
  Future<void> insertRandomData(int length) {
    return db.batch((b) {
      b.insertAll(
        mainTable,
        Iterable.generate(length, (i) => createRandomRow(i).toCompanion()),
      );
    });
  }

  SimpleHighlight<T1, T1Data> _simpleHighlight(int columnIndex) =>
      SimpleHighlight(
        table: fts5Table,
        columnIndex: columnIndex,
        start: ZeroWidth.start,
        end: ZeroWidth.end,
      );

  late final idExpr = fts5Table.fts5RowId;
  late final titleExpr = _simpleHighlight(0);
  late final contentExpr = _simpleHighlight(1);
  late final insertDateExpr = CustomExpression<DateTime>(
    mainTable.insertDate.name,
  );
  late final List<Expression> searchExprList = [
    idExpr,
    titleExpr,
    contentExpr,
    insertDateExpr,
  ];

  @override
  Future<List<MainTableRow>> search(String value, Tokenizer tokenizer) async {
    final query = fts5Table.selectOnly()
      ..addColumns(searchExprList)
      ..where(
        fts5Table.match(switch (tokenizer) {
          Tokenizer.simple => SimpleQuery(value),
          Tokenizer.jieba => JiebaQuery(value),
        }),
      );
    final result = await query.get();
    return result
        .map(
          (it) => MainTableRow(
            id: it.read(idExpr)!,
            title: it.read(titleExpr)!,
            content: it.read(contentExpr)!,
            insertDate: it.read(insertDateExpr)!,
          ),
        )
        .toList();
  }

  @override
  Future<void> updatePinyinDict(String newPath) async {
    await db.selectExpressions([PinyinDict(newPath)]).getSingle();
    await db.intoFts5(fts5Table).rebuild();
  }

  @override
  Future<List<MainTableRow>> selectAll() async {
    final items = await mainTable.select().get();
    return items
        .map(
          (it) => MainTableRow(
            id: it.id,
            title: it.title,
            content: it.content,
            insertDate: it.insertDate,
          ),
        )
        .toList();
  }

  @override
  Future<int> selectCount() async {
    final countExpr = mainTable.id.count();
    final query = mainTable.selectOnly()..addColumns([countExpr]);
    final result = await query.getSingle();
    return result.read(countExpr) ?? 0;
  }

  @override
  Future<void> updateAll() async {
    final mainTableRowList = await selectAll();
    db.batch((b) {
      for (int i = 0; i < mainTableRowList.length; i++) {
        b.update(
          mainTable,
          createRandomRow(i).toCompanion(),
          where: (t) => t.id.equals(mainTableRowList[i].id),
        );
      }
    });
  }
}

extension _MainTableRowDrift on MainTableRow {
  MainCompanion toCompanion() {
    return MainCompanion(
      title: Value(title),
      content: Value(content),
      insertDate: Value(insertDate),
    );
  }
}
