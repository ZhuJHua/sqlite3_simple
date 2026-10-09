# sqlite3_simple

[![Pub Package](https://img.shields.io/pub/v/sqlite3_simple?style=for-the-badge&logo=dart)](https://pub.dev/packages/sqlite3_simple) [![CI](https://img.shields.io/github/actions/workflow/status/SageMik/sqlite3_simple/ci.yml?branch=main&label=CI&style=for-the-badge&logo=github&logoColor=white)](https://github.com/SageMik/sqlite3_simple/actions/workflows/ci.yml)

![Android](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white) ![iOS](https://img.shields.io/badge/iOS-black?style=for-the-badge&logo=ios&logoColor=white) ![MacOS](https://img.shields.io/badge/MAC%20OS-black?style=for-the-badge&logo=apple&logoColor=white) ![Windows](https://img.shields.io/badge/Windows-0078d7?style=for-the-badge&logo=gitforwindows&logoColor=white) ![Linux](https://img.shields.io/badge/Linux-FCC624?style=for-the-badge&logo=linux&logoColor=black)

基于 [Simple](https://github.com/wangfenjin/simple) (支持中文和拼音的 SQLite FTS5 全文搜索扩展) 和 [sqlite3.dart](https://github.com/simolus3/sqlite3.dart) 的 **纯 Dart** 库，用于 SQLite 中文和拼音全文搜索。

> [!IMPORTANT]
>
> `3.0.0` 起原生库改由 [Dart Hooks](https://dart.dev/tools/hooks) 从随包源码编译，不再需要任何平台配置，本库也不再依赖 Flutter。同时移除了 Web 支持，Web 用户请停留在 `2.x`。详见 [CHANGELOG](CHANGELOG.md)。

> [!TIP]
>
> `sqlite3` 在 [`3.0.0`](https://github.com/simolus3/sqlite3.dart/releases/tag/sqlite3-3.0.0) 即 v3 版本引入了 [Dart Hooks](https://dart.dev/tools/hooks) 管理 SQLite 原生库（Native Library），与 v2 版本不再兼容。本库基于 v3 版本，v2 请查看 [`v1` 分支](https://github.com/SageMik/sqlite3_simple/tree/v1)，使用 `sqlite3_simple: ^2.0.0` 以下的版本。

| 支持平台                                                                                                        | 示例                               |
|-------------------------------------------------------------------------------------------------------------|----------------------------------|
| **Android ([example.apk](https://github.com/SageMik/sqlite3_simple/releases/download/v2.3.0/example.apk))** | ![Android](doc/img/android.webp) |
| **iOS**                                                                                                     | ![iOS](doc/img/ios.webp)         |
| **Windows**                                                                                                 | ![Windows](doc/img/windows.webp) |
| **MacOS**                                                                                                   | ![MacOS](doc/img/macos.webp)     |
| **Linux**                                                                                                   | ![Linux](doc/img/linux.webp)     |

## 目录

- [前置准备](#前置准备)
- [快速开始](#快速开始)
  - [1. 添加 `sqlite3` 依赖](#1-添加-sqlite3-依赖)
  - [2. 添加本库并导入依赖](#2-添加本库并导入依赖)
  - [3. 加载 Simple 扩展](#3-加载-simple-扩展)
  - [4. 打开数据库](#4-打开数据库)
  - [5. 创建主表、FTS5 虚表和触发器](#5-创建主表fts5-虚表和触发器)
  - [6. 查询](#6-查询)
- [从其他分词器迁移](#从其他分词器迁移)
- [致谢](#致谢)

## 前置准备

SQLite 通过 [SQLite FTS5 Extension](https://sqlite.org/fts5.html) 提供全文搜索 (Full-Text Search) 功能；

Dart 提供 FFI 以调用 SQLite、Simple 等 C/C++ 库；

本库通过 [Simple](https://github.com/wangfenjin/simple) 实现中文和拼音全文搜索，通过 [`sqlite3`](https://github.com/simolus3/sqlite3.dart/tree/main/sqlite3) 操作数据库和加载自定义扩展。

请参阅相关文档，或 [`example`](example) 的具体示例，以构建和操作数据库。

> [!TIP]
>
> Simple 的 C++ 源码、cppjieba 头文件和拼音表都随包分发，由 [`hook/build.dart`](hook/build.dart) 在构建时调用本机 C++ 工具链编译成 [code asset](https://dart.dev/tools/hooks#assets)。构建机需要有对应平台的工具链（Android NDK / Xcode / MSVC / gcc），但**不需要 CMake**。
>
> 本库通过 [`sqlite3`](https://github.com/simolus3/sqlite3.dart/tree/main/sqlite3) 管理数据库，因此理论上任何依赖于 `sqlite3` 的 Flutter 库，均可通过本库实现中文和拼音全文搜索，例如 [`drift`](https://github.com/simolus3/drift)、[`sqflite_common_ffi`](https://github.com/tekartik/sqflite/tree/master/sqflite_common_ffi)，可在 [`example/lib/data/impl`](example/lib/data/impl) 查看具体示例。

## 快速开始

### 1. 添加 `sqlite3` 依赖

执行如下命令行：

```shell
dart pub add sqlite3    # Flutter 项目用 flutter pub add
```

 `sqlite3` 包含了 SQLite 原生库的 Dart FFI 绑定，以及通过 [Dart Hooks](https://dart.dev/tools/hooks) 管理原生库的流程。如需自定义 SQLite 原生库，可参考[其文档说明](https://github.com/simolus3/sqlite3.dart/blob/main/sqlite3/doc/hook.md)进行配置。

### 2. 添加本库并导入依赖

```shell
dart pub add sqlite3_simple    # Flutter 项目用 flutter pub add
```

```dart
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';
```

### 3. 加载 Simple 扩展

```dart
sqlite3.loadSimpleExtension();
```

如需启用 结巴分词 (Jieba) ，还要安装结巴词典。词典以 zlib 压缩内嵌在原生库中，`installJiebaDict()` 负责把它解压到磁盘 —— cppjieba 只能从文件路径读取词典，没有从内存加载的接口。

最省事的写法是在加载扩展时一起做：

```dart
sqlite3.loadSimpleExtension(jiebaDictDir: someDir);
```

不传 `jiebaDictDir` 就只注册扩展，`simple_query()` 和拼音检索可用，但调用 `jieba_query()` 会因为找不到词典而**直接中止进程**（cppjieba 用的是硬断言而非错误码）。

`jiebaDictDir` 建议给一个持久目录；不给的话 `installJiebaDict()` 默认写系统临时目录，可能被系统回收：

```dart
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';

final docDir = await getApplicationDocumentsDirectory();
final jiebaDictPath = join(docDir.path, "cpp_jieba");

sqlite3.loadSimpleExtension(jiebaDictDir: jiebaDictPath);
```

词典路径写进的是**进程级的原生全局变量**，由此构造的分词器是函数内静态对象。所以**一次调用覆盖整个进程的所有连接、连接池和 isolate**，不需要在每条连接上执行 `SELECT jieba_dict(...)`。目录里留有内容戳，重复调用会跳过解压（冷启动约 40 ms，命中戳约 0 ms）。

`installJiebaDict()` 是同步的，可以在同步构造函数里调用。需要用自定义词典目录时，`SELECT jieba_dict('路径')` 仍然可用，`jiebaDictStatement(dir)` 会帮你拼好这条语句。

> [!TIP]
>
> 只需要 `simple` 分词器和拼音检索、用不上结巴的项目，可以在自己的 `pubspec.yaml` 里关掉词典，原生库体积从约 2.8 MB 降到约 0.7 MB：
>
> ```yaml
> hooks:
>   user_defines:
>     sqlite3_simple:
>       jieba: false
> ```

### 4. 打开数据库

参阅 [`sqlite3`](https://github.com/simolus3/sqlite3.dart/tree/main/sqlite3) 的说明，通过 `sqlite3.open()` 或 `sqlite3.openInMemory()` 打开数据库。

```dart
final db = sqlite3.open('$filename');
```

结巴分词器是在**首次** `jieba_query()` 时才构造的（约 115 ms），之后的调用和后开的连接都复用同一个实例。推荐在正式查询前预热一次，把这段开销挪出热路径：

```dart
db.select("SELECT jieba_query('Jieba分词初始化（提前加载避免后续等待）')");
```

上述初始化逻辑可以参考 [`example/lib/data/impl/sqlite3/sqlite3_impl.dart`](./example/lib/data/impl/sqlite3/sqlite3_impl.dart)。

#### 加密数据库（SQLCipher / SQLite3MultipleCiphers）

`sqlite3` 可以通过 user-define 换用 SQLCipher 或 SQLite3MultipleCiphers 构建。这类库要求 `PRAGMA key` 是连接上的第一条语句，而 `sqlite3_auto_extension` 注册的扩展在 `sqlite3_open` **内部**、拿到连接之前就已经执行：此时 schema 读不出来，FTS5 API 又只能通过 `SELECT fts5(?1)` 取得，分词器注册会失败。本库把这一种失败（`SQLITE_NOTADB`）视为"稍后注册"，打开照常成功，`simple_query()` 等 SQL 函数也照常可用；分词器在 `PRAGMA key` 之后按连接补注册一次即可：

```dart
final db = sqlite3.open(path);
db.execute("PRAGMA key = \"x'...'\"");
registerSimpleTokenizer(db);
```

连接池里的每条连接都要这样做（例如 drift 的 `NativeDatabase(setup:)` 回调）。在非加密库或已经注册过的连接上调用它是无害的。

### 5. 创建主表、FTS5 虚表和触发器

根据 [SQLite FTS5 Extension](https://sqlite.org/fts5.html) 的说明和实际项目需求，创建主表、FTS5 虚表和触发器，例如 [`Sqlite3Fts5Creator.createMainAndFts5()`](./example/lib/data/impl/sqlite3/sqlite3_dao.dart)：
  
```dart
const fts5Tokenizer = "simple";
const mainTable = "custom";
const id = "id",
    title = "title",
    content = "content",
    insertDate = "insert_date";
const fts5Table = "t1";

Future<void> createMainAndFts5(CommonDatabase db) async {
  /// 主表
  db.execute('''
    CREATE TABLE $mainTable (
      $id INTEGER PRIMARY KEY AUTOINCREMENT, 
      $title TEXT, 
      $content TEXT, 
      $insertDate INTEGER
    );
  ''');

  /// FTS5虚表
  db.execute('''
    CREATE VIRTUAL TABLE $fts5Table USING fts5(
      $title, $content, $insertDate UNINDEXED, 
      tokenize = '$fts5Tokenizer', 
      content = '$mainTable', 
      content_rowid = '$id'
    );
  ''');

  /// 触发器
  const newInsert = '''
    INSERT INTO $fts5Table(rowid, $title, $content, $insertDate) 
      VALUES (new.$id, new.$title, new.$content, new.$insertDate);
  ''';
  const deleteInsert = '''
    INSERT INTO $fts5Table($fts5Table, rowid, $title, $content, $insertDate) 
      VALUES ('delete', old.$id, old.$title, old.$content, old.$insertDate);
  ''';
  db.execute('''
    CREATE TRIGGER ${mainTable}_insert AFTER INSERT ON $mainTable BEGIN 
      $newInsert
    END;
  ''');
  db.execute('''
    CREATE TRIGGER ${mainTable}_delete AFTER DELETE ON $mainTable BEGIN 
      $deleteInsert
    END;
  ''');
  db.execute('''
    CREATE TRIGGER ${mainTable}_update AFTER UPDATE ON $mainTable BEGIN 
      $deleteInsert
      $newInsert
    END;
  ''');
}
```

### 6. 查询

参阅 [Simple](https://github.com/wangfenjin/simple) 的说明，根据需要调用 `jieba_query`、`simple_query`、`highlight`、`simple_highlight` 进行查询。

#### `simple_query` 还是 `jieba_query`？

两者都返回**拼好的 MATCH 查询串**，可以直接绑进 `WHERE ... MATCH ?`。区别只在汉字段：

| 输入 | `simple_query` | `jieba_query` |
|---|---|---|
| `苹果` | `"苹" AND "果"` | `"苹果"` |
| `清华大学` | `"清" AND "华" AND "大" AND "学"` | `"清华大学"` |
| `pingguo` | `( p+i+n+g+g+u+o* OR ping+gu+o* OR ping+guo* OR pingguo* )` | 完全相同 |
| `pg` | `( p+g* OR pg* )` | 完全相同 |
| `Jieba分词` | `( j+i+e+... ) AND "分" AND "词"` | `( j+i+e+... ) AND "分词"` |

**拉丁字母段两者逐字相同**（都走拼音音节切分），汉字段 `jieba_query` 用的是结巴切出的词短语而不是逐字 AND，精度更高。所以装了词典的话，`jieba_query` 可以当作 `simple_query` 的严格改进版单独使用，不需要按输入形态分流。

只有在不想付出结巴词典那 2 MB 体积时才需要 `simple_query`（配合 `jieba: false`）。

#### 拼音查询的边界

一个**连续的拉丁串**只会按两种方式展开：整串当首字母缩写，或整串切分成完整音节。**两者不能在同一串里混用**：

```
xihu           → ( x+i+h+u* OR xi+hu* OR xihu* )        ✅ 命中「西湖边散步」
xhbsb          → ( x+h+b+s+b* OR xhbsb* )               ✅ 五个首字母
xihubiansanbu  → ( ... OR xi+hu+bian+san+bu* OR ... )   ✅ 完整音节切分
xhbsanbu       → ( x+h+b+s+a+n+b+u* OR xhbsanbu* )      ❌ 混用，搜不到
```

最后一例失败的原因是：首字母那条路径把 `xhbsanbu` 的 8 个字母当成 8 个汉字的首字母，而「西湖边散步」只有 5 个字；同时这个串又没有合法的完整音节切分。

**用空格分开即可**，每段独立展开后按 AND 组合：

```
xh sanbu   → ( x+h* OR xh* ) AND ( s+a+n+b+u* OR san+bu* OR sanbu* )   ✅
西湖 sanbu  → "西" AND "湖" AND ( s+a+n+b+u* OR san+bu* OR sanbu* )      ✅
```

汉字和拼音混着搜也是同理，空格分段就行。

#### 高亮

FTS5 内置的 `highlight()` / `snippet()` 可以直接用：分词器报给 `xToken` 的是**输入文本的字节偏移**，拼音等同位 token 打了 `FTS5_TOKEN_COLOCATED`，所以在 external content 表上取到的是原文片段，拼音查询也能正确标中对应的汉字。`simple_highlight()` 是 Simple 自带的版本，行为类似。

#### `prefix` 索引

FTS5 的 `prefix='2'` 在 simple 分词器下**基本是冗余的**。两个量级的实测（macOS arm64，文件库，每条查询 50 次取平均）：

5000 行合成中文，单列：

| | 索引体积 | `苹果` | `pingguo` | `pg` | `sj` |
|---|---|---|---|---|---|
| 不带 prefix | 1.38 MB | 0.060 ms | 0.092 ms | 0.311 ms | 0.65 ms |
| `prefix='2'` | 1.69 MB (+23%) | 0.060 ms | 0.095 ms | 0.313 ms | 0.55 ms |

20000 篇日记体量的文本，两列 + external content，VACUUM 后比体积：

| | 库体积 | `今天` | `西湖 散步` | `pingguo` | `sanbu` | `xh` | `sb` | `tq` |
|---|---|---|---|---|---|---|---|---|
| 不带 prefix | 10.70 MB | 1.172 ms | 0.348 ms | 0.042 ms | 0.854 ms | 3.647 ms | 2.525 ms | 2.237 ms |
| `prefix='2'` | 13.27 MB (+24%) | 1.415 ms | 0.356 ms | 0.045 ms | 0.782 ms | 3.111 ms | 2.630 ms | 1.824 ms |

两个规模上体积开销都是 23~24%，而耗时差异**没有一致方向**（有的快有的慢，都在噪声范围内）。首字母查询的成本在拼音候选的 OR 展开上，不在前缀索引上，所以前缀索引省不下什么。建议不加。

复现脚本见 [`tool/bench_prefix.dart`](tool/bench_prefix.dart)。

#### 示例

例如 [`Sqlite3Dao.search()`](./example/lib/data/impl/sqlite3/sqlite3_dao.dart)：


```dart
/// 通过指定分词器 [tokenizer] 搜索， [tokenizer] 取值：jieba, simple
Future<List<MainTableRow>> search(String value, Tokenizer tokenizer) async {
  const wrapperSql = "'${ZeroWidth.start}', '${ZeroWidth.end}'";
  final resultSet = db.select('''
    SELECT 
      rowid AS $id, 
      simple_highlight($fts5Table, 0, $wrapperSql) AS $title, 
      simple_highlight($fts5Table, 1, $wrapperSql) AS $content, 
      $insertDate 
    FROM $fts5Table 
    WHERE $fts5Table MATCH ${tokenizer.name}_query(?);
  ''', [value]);
  return _toMainTableRows(resultSet);
}
```

## 从其他分词器迁移

FTS5 的分词器是写进表定义里的，换分词器必须**重建 FTS 虚表**，不能原地改。

要注意的是重建时**触发器也要一起删掉再建**。同步主表和 FTS 表的那几个触发器独立于虚表存在，`DROP TABLE` 不会带走它们，而多数 ORM（例如 drift）生成的 `CREATE TRIGGER` 不带 `IF NOT EXISTS`，于是重建时会撞上已存在的触发器直接报错：

```sql
DROP TRIGGER IF EXISTS custom_insert;
DROP TRIGGER IF EXISTS custom_delete;
DROP TRIGGER IF EXISTS custom_update;
DROP TABLE IF EXISTS t1;
-- 然后按新的 tokenize='simple' 重新创建虚表和触发器
INSERT INTO t1(t1) VALUES('rebuild');
```

`DROP TABLE IF EXISTS` 不要求分词器可用：即使库里存着一个当前进程认不出的分词器名，删表也能正常执行。所以从一个已经卸载的扩展迁移过来不会卡死。

### 两种失败模式的区别

如果迁移没做干净，读者需要知道哪种情况是致命的：

| 情形 | 表现 | 严重程度 |
|---|---|---|
| 库里的分词器名当前不可用 | `CREATE VIRTUAL TABLE` 和查询抛 `SqliteException(1): no such tokenizer: ...`，`DROP TABLE` 仍可执行 | **局部、可恢复**。进程存活，其他 SQL 正常，捕获异常即可降级 |
| 启用了结巴但没装词典 | cppjieba 在首次 `jieba_query()` 构造分词器时命中硬断言，**直接中止进程** | **致命、无法捕获**。不是异常，是 `abort()` |

所以分词器名对不上顶多是搜不出东西，而词典缺失会让应用直接消失。这也是 [`installJiebaDict`](#3-加载-simple-扩展) 要在第一次 `jieba_query()` 之前调用、且目录必须持久的原因 —— 临时目录被系统回收后，表现就是「用了一阵子之后突然崩」。

## 致谢

[Simple](https://github.com/wangfenjin/simple)：支持中文和拼音的 SQLite FTS5 全文搜索扩展。

[sqlite3.dart](https://github.com/simolus3/sqlite3.dart)：SQLite3 的 Dart FFI 绑定。

[extended_text](https://github.com/fluttercandies/extended_text)：Flutter Text 的扩展组件，支持特殊文本效果。

[cppjieba](https://github.com/yanyiwu/cppjieba)：C++ 版结巴中文分词。

[pinyin-data](https://github.com/mozillazg/pinyin-data)：汉字拼音数据，本库使用其 `zdic.txt`。

[Riverpod](https://github.com/rrousselGit/riverpod)：响应式缓存与数据绑定框架，用于应用的状态管理。
