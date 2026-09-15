# 第三方组件

本包分发以下第三方源码与数据，各自许可如下。

机器可读的版本在包根的 [`third_party.json`](third_party.json)，形状是
`[{"packages": [...], "text": "<许可全文>"}]`，供在构建期生成许可清单的项目直接读取
（例如通过 `package_config.json` 定位本包后读该文件），不必解析本文档。

## Simple

- 来源：https://github.com/wangfenjin/simple（commit `45db071ba8043ffe8a2e5dfe41f9d68fb477576c`）
- 位置：`src/simple/`
- 许可：MIT / GPL-3.0-or-later 双许可，**本包按 MIT 使用**。完整文本见 `src/simple/LICENSE`。
- 改动：无。源文件按原样编译。`simple_tokenizer.cc` 用到 `std::back_inserter` 却没有 include `<iterator>`（MSVC 在关闭 jieba 时会因此编译失败），这一点通过 `src/compat/missing_includes.h` 强制包含来补，而不是修改 vendored 源码。

## cppjieba

- 来源：https://github.com/yanyiwu/cppjieba（tag `194c144d8b5ed1baf3190d07c5226e804454ab47`）
- 位置：`src/cppjieba/`（`include/cppjieba/` 与 `deps/limonp/`）
- 许可：MIT，见 `src/cppjieba/LICENSE`。
- 改动：无。仅取头文件，未包含 `dict/`、`test/` 与 gtest。

## cppjieba 词典

- 来源：cppjieba 仓库 `dict/`
- 位置：`src/data/jieba/*.z`（zlib 压缩）
- 许可：MIT，同 cppjieba。
- 改动：`idf.utf8` 只保留前 512 行。Simple 只调用 `jieba.Cut()`，从不走 `KeywordExtractor`，但 `cppjieba::Jieba` 的构造函数要求该文件存在且非空。完整 idf 会让内嵌数据多出约 2.1 MB。

## pinyin-data

- 来源：https://github.com/mozillazg/pinyin-data（tag `v0.15.0`，文件 `zdic.txt`）
- 位置：`src/data/zdic.txt`
- 许可：MIT，见 `src/data/LICENSE.pinyin-data`。
- 改动：剥去注释行与行尾空白；修正 `U+277AA` 的 `là,lliè` 为 `là,liè`。结果与 `sqlite3_simple` 2.x 所用数据逐字节一致。

## SQLite 扩展头文件

- 来源：SQLite 官方 amalgamation（`sqlite3.h`、`sqlite3ext.h`）
- 位置：`src/sqlite/`
- 许可：公有领域。
- 说明：只用于编译可加载扩展，不链接进产物。
