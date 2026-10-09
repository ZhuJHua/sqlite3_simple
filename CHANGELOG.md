## 3.0.0

原生库管理方式整体重做：Simple 扩展改为随包分发 C++ 源码，由 [Dart Hooks](https://dart.dev/tools/hooks) 在构建时用 `package:native_toolchain_c` 编译成 code asset。本库因此变成**纯 Dart 包**，不再依赖 Flutter。

### 破坏性变更

- **[移除]** 移除 Web 平台支持。Web 用户请停留在 `2.x`。
- **[移除]** 移除对 `flutter`、`flutter_web_plugins`、`plugin_platform_interface`、`wasd`、`web` 的依赖；本库不再是 Flutter plugin，`pubspec.yaml` 中不再有 `flutter.plugin` 段。
- **[变更]** `saveJiebaDict()` 被**同步**的顶层函数 `installJiebaDict()` 取代，且不再需要在连接上执行返回的 SQL：
  ```dart
  // 2.x
  final sql = await sqlite3.saveJiebaDict(path, overwriteWhenExist: true);
  db.execute(sql);
  // 3.0.0
  sqlite3.loadSimpleExtension(jiebaDictDir: path);   // 或单独调 installJiebaDict(dir: path)
  ```
  词典路径通过新导出的 C 函数写进原生全局变量，而不再走 `SELECT jieba_dict(...)`。因为分词器是进程级的函数内静态对象，**一次调用即覆盖所有连接、连接池和 isolate**。同步意味着它可以在同步的数据库构造函数里调用。不传 `dir` 时写入系统临时目录下按内容寻址的子目录，目录内留有内容戳，重复调用跳过解压。
  `jiebaDictStatement(dir)` 保留了拼 `SELECT jieba_dict(...)` 的能力，供需要自定义词典目录的场景使用。
- **[移除]** 移除 `loadSimpleExtension()` 的 `overrideOpen` 参数。原生库现在是 code asset，由 `@Native` 直接绑定，不再经过 `DynamicLibrary`。
- **[移除]** 移除 `package:sqlite3_simple/assets.dart` 和其中的 `JiebaDictAssets`（依赖 Flutter 的 `rootBundle`）。`JiebaDictType` 保留，改从主入口导出。
- **[变更]** 结巴词典不再作为 Flutter asset 分发，改为 zlib 压缩后内嵌在原生库中（约 2.0 MB）。`saveJiebaDict()` 负责解压落盘 —— cppjieba 只能从文件路径读取词典，没有从内存加载的接口。
- **[变更]** 最低依赖 `sqlite3: ^3.5.2`。

### 新增

- **[新增]** `dart test` / `dart run` 可用：包内含纯 Dart 测试和 [`example/sqlite3_simple_example.dart`](example/sqlite3_simple_example.dart)。
- **[新增]** `jieba: false` 的 user-define 开关，去掉结巴词典后原生库从约 2.8 MB 降到约 0.7 MB：
  ```yaml
  hooks:
    user_defines:
      sqlite3_simple:
        jieba: false
  ```
- **[新增]** `defaultJiebaDictDir()`，用于在不写盘的前提下查询默认词典目录。
- **[新增]** 包根 `third_party.json`，机器可读的第三方许可清单，供在构建期生成许可页的项目直接读取。
- **[新增]** 支持 SQLCipher / SQLite3MultipleCiphers 等加密库：`sqlite3_auto_extension` 在 `sqlite3_open` 内部、`PRAGMA key` 之前运行，此时 schema 不可读，而 FTS5 API 只能通过 `SELECT fts5(?1)` 取得，分词器注册会以 `SQLITE_NOTADB` 失败。入口现在把这一种失败视为"稍后注册"而不是让打开失败（SQL 函数照常注册），新增 `registerSimpleTokenizer(db)` 供 `PRAGMA key` 之后按连接补注册。本包自己的测试改在 SQLCipher 构建上跑（`hooks.user_defines.sqlite3.source: sqlcipher`，只影响本包的 `dart test`）。

### 内部

- **[移除]** 删除 `android/`、`darwin/`、`linux/`、`windows/` 四个平台目录，以及对 Maven 制品 `io.github.sagemik:simple-native-android`、预编译 `simple.dll` / `CSimple.xcframework` 和 Linux 端 `FetchContent` 现场编译的依赖。
- **[变更]** 拼音表改用 [pinyin-data v0.15.0 的 `zdic.txt`](https://github.com/mozillazg/pinyin-data/blob/v0.15.0/zdic.txt)，与 `2.x` 使用的数据一致。
- **[新增]** vendor [wangfenjin/simple](https://github.com/wangfenjin/simple) 源码与 [cppjieba](https://github.com/yanyiwu/cppjieba) 头文件；用一个约 100 行的 shim 替代 CMakeRC，vendored 源码未作修改。
- **[变更]** Android 改为静态链接 libc++（`cppLinkStdLib: 'c++_static'`）。`native_toolchain_c` 默认 `c++_shared`，需要 APK 里存在 `libc++_shared.so`，而本包已经没有 Gradle 模块去提供它；库对外只有 C ABI，静态链接是安全的。

## 2.3.0

- **[新增]** 新增 [Swift Packager Manager 支持](https://docs.fluttercn.cn/packages-and-plugins/swift-package-manager/for-plugin-authors) ([#25](https://github.com/SageMik/sqlite3_simple/issues/25)) 。
- **[优化]** 优化 Web 示例代码，使用子集化字体，提高加载速度。

## 2.2.0

- **[新增]** 重构代码，新增 Web 平台支持。
- **[优化]** 增加 `SELECT pinyin_dict()` 切换拼音文件示例，优化示例代码。

## 2.1.0

- **[ 原生库版本 ]** 更新至 [simple v0.7.1](https://github.com/wangfenjin/simple/releases/tag/v0.7.1) 。`Nv1.0.6` 基于当时原生库的最新提交进行构建，以修复 [结巴分词搜索 `C#` 出错](https://github.com/wangfenjin/simple/issues/176) 的问题，但 `Nv2.0.0` 又将版本降回至 [v0.5.2](https://github.com/wangfenjin/simple/releases/tag/v0.5.2) 导致问题复现，现重新升级以解决此问题。
- **[修复]** 修复示例程序高亮文本相比原文本有宽高上有微小变化的问题，正确替换零宽字符 ([#20](https://github.com/SageMik/sqlite3_simple/issues/20))。
- **[修复]** 修复错误依赖 `package:archive` 的问题，该依赖只用于开发时下载原生库 ([#22](https://github.com/SageMik/sqlite3_simple/issues/22))。

## 2.0.0

* 迁移至 sqlite3: ^3.0.0 即 v3 版本，使用 Dart Hooks 构建 SQLite 原生库。
* 更新 Simple 原生库至 [v0.5.2](https://github.com/wangfenjin/simple/tree/v0.5.0) 。自当前版本即 `2.0.0` 起，本库所用拼音文件替换为 [`zdic.txt`](https://github.com/SageMik/sqlite3_simple/blob/simple-native/zdic.txt) ，以解决原拼音文件存在大量不常用读音的问题（例如输入q，会匹配到 `示(U+793A, qí)`、`客(U+5BA2, qià)` 等）

## 1.0.7

* 增加 [drift](https://github.com/simolus3/drift) 示例 (#13)
* 更换 AssetManifest API (#14)

## 1.0.6

* 增加 [sqflite_common_ffi](https://github.com/tekartik/sqflite/tree/master/sqflite_common_ffi) 示例 (#7) 。
* 更新 Simple 原生库至 [最新提交](https://github.com/wangfenjin/simple/tree/2d950e132028fcdb5718e78a79dd9d5213f13c73)，修复结巴分词搜索 `C#` 错误。
* 清理鸿蒙适配代码。

## 1.0.5

* 更新 Simple 原生库至 [v0.5.0](https://github.com/wangfenjin/simple/tree/v0.5.0) 。
* 由于 [sqlite-ohos.dart](https://github.com/SageMik/sqlite3-ohos.dart) 崩溃问题，暂时停止 HarmonyOS NEXT 适配，删除相关说明。

## 1.0.4

* 新增 HarmonyOS 和 Linux 支持。
* 通过 [`sharedDarwinSource`](https://docs.flutter.cn/packages-and-plugins/developing-packages#shared-ios-and-macos-implementations) 共享 iOS 和 MacOS 实现。

## 1.0.3

* 新增 `overrideOpen` 参数，允许用户自行加载 Simple 原生库。
* 更新 Simple 原生库至 [最新提交](https://github.com/wangfenjin/simple/tree/632fd7ba710ff54b8c6de1220bb47253132b94e5) 。
* 更新 `sqlite3` 至 `2.4.7` 。

## 1.0.2

* 更新 iOS 编译工具链。
* 补充 M芯片 iOS 模拟器 支持 ([#3](https://github.com/SageMik/sqlite3_simple/issues/3)) 。
* 修复最新版本 Android Studio Ladybug | 2024.2.1 Patch 2 (JDK 21) 无法运行 Android 示例的问题 ([#4](https://github.com/SageMik/sqlite3_simple/issues/4))。

## 1.0.1

* 新增 Windows、MacOS 支持。

## 1.0.0

* 首次提交，实现 Android 和 iOS 适配。
