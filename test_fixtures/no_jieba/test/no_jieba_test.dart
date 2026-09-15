import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';
import 'package:test/test.dart';

/// 关掉词典之后：simple 分词器和拼音检索照常，结巴相关的一切要么不存在，
/// 要么给出可诊断的错误 —— 而不是在 cppjieba 里硬断言中止进程。
void main() {
  late Database db;

  setUpAll(loadSimpleExtension);

  setUp(() {
    db = sqlite3.openInMemory();
    db
      ..execute("CREATE VIRTUAL TABLE t USING fts5(body, tokenize='simple')")
      ..execute("INSERT INTO t(body) VALUES ('中文分词与拼音检索')");
  });

  tearDown(() => db.close());

  List<String> search(String query) => db
      .select('SELECT body FROM t WHERE t MATCH simple_query(?)', [query])
      .map((row) => row['body'] as String)
      .toList();

  test('simple tokenizer and pinyin search still work', () {
    expect(search('中文'), hasLength(1));
    expect(search('zhongwen'), hasLength(1));
    expect(search('zwfc'), hasLength(1));
  });

  test('simple_highlight is registered', () {
    final marked = db.select(
      'SELECT simple_highlight(t, 0, ?, ?) AS h FROM t WHERE t MATCH simple_query(?)',
      ['[', ']', '中文'],
    );
    expect(marked.single['h'] as String, contains('['));
  });

  test('installJiebaDict fails with a diagnosable error', () {
    expect(
      installJiebaDict,
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('jieba: false'), contains('no jieba dictionary')),
        ),
      ),
    );
  });

  test('jieba SQL functions are not registered', () {
    // USE_JIEBA 没定义时 entry.cc 不会注册它们。
    expect(
      () => db.select("SELECT jieba_query('中文')"),
      throwsA(isA<SqliteException>()),
    );
  });
}
