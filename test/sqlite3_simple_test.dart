import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_simple/sqlite3_simple.dart';
import 'package:test/test.dart';

void main() {
  late Database db;

  setUpAll(loadSimpleExtension);

  setUp(() {
    db = sqlite3.openInMemory();
    db
      ..execute('CREATE TABLE notes(id INTEGER PRIMARY KEY, body TEXT)')
      ..execute(
        "CREATE VIRTUAL TABLE fts USING fts5(body, tokenize='simple', "
        "content='notes', content_rowid='id')",
      );
  });

  tearDown(() => db.close());

  void insert(List<String> bodies) {
    for (final body in bodies) {
      db.execute('INSERT INTO notes(body) VALUES (?)', [body]);
    }
    db.execute("INSERT INTO fts(fts) VALUES('rebuild')");
  }

  List<String> search(String query) => db
      .select('SELECT body FROM fts WHERE fts MATCH simple_query(?)', [query])
      .map((row) => row['body'] as String)
      .toList();

  test('registers the simple tokenizer', () {
    insert(['今天天气不错', '数据库全文搜索']);
    expect(search('天气'), ['今天天气不错']);
  });

  test('matches on full pinyin', () {
    insert(['中文分词', '英文单词']);
    expect(search('zhongwen'), ['中文分词']);
  });

  test('matches on pinyin initials', () {
    insert(['中文分词', '英文单词']);
    expect(search('zwfc'), ['中文分词']);
  });

  test('simple_highlight marks the matched source text', () {
    insert(['今天天气不错']);
    final marked = db.select(
      'SELECT simple_highlight(fts, 0, ?, ?) AS h FROM fts '
      'WHERE fts MATCH simple_query(?)',
      ['[', ']', '天气'],
    );
    // simple's tokenizer emits colocated tokens, so the marked span can be
    // wider than the query ("今[天天气]不错") — what matters is that the
    // source text is marked up rather than the index terms.
    final highlighted = marked.single['h'] as String;
    expect(highlighted, startsWith('今'));
    expect(
      RegExp(r'\[[^\]]*天气[^\]]*\]').hasMatch(highlighted),
      isTrue,
      reason: highlighted,
    );
  });

  test('pinyin_dict is registered', () {
    expect(
      () => db.select("SELECT pinyin_dict('')"),
      returnsNormally,
      reason: 'an empty path resets to the built-in table',
    );
  });

  group('jieba', () {
    test('installJiebaDict unpacks the embedded dictionary', () {
      final dir = Directory.systemTemp.createTempSync('jieba_dict_test');
      addTearDown(() => dir.deleteSync(recursive: true));

      expect(installJiebaDict(dir: dir.path), dir.path);

      for (final type in JiebaDictType.values) {
        final file = File('${dir.path}/${type.filename}');
        expect(file.existsSync(), isTrue, reason: '${type.filename} missing');
      }
      // The real dictionary, not a stub.
      expect(
        File('${dir.path}/jieba.dict.utf8').lengthSync(),
        greaterThan(5000000),
      );
    });

    test('jieba_query works without running jieba_dict() on the connection', () {
      // installJiebaDict writes the path into a process-wide native global, so
      // a connection opened afterwards — on this or any other isolate — picks
      // it up with no per-connection statement.
      installJiebaDict();
      final fresh = sqlite3.openInMemory();
      addTearDown(fresh.close);

      final tokens = fresh.select("SELECT jieba_query('我来到北京清华大学') AS q");
      expect(tokens.single['q'] as String, contains('清华大学'));
    });

    test('jieba_query segments Chinese text', () {
      installJiebaDict();
      insert(['我来到北京清华大学']);

      final hits = db
          .select('SELECT body FROM fts WHERE fts MATCH jieba_query(?)', [
            '清华大学',
          ])
          .map((row) => row['body'] as String)
          .toList();
      expect(hits, ['我来到北京清华大学']);
    });

    test('installJiebaDict is a no-op once the stamp is present', () {
      final dir = Directory.systemTemp.createTempSync('jieba_dict_stamp');
      addTearDown(() => dir.deleteSync(recursive: true));

      installJiebaDict(dir: dir.path);
      final dict = File('${dir.path}/jieba.dict.utf8');
      final before = dict.statSync().modified;

      installJiebaDict(dir: dir.path);
      expect(dict.statSync().modified, before);
    });

    test('jieba_dict() SQL still works for a custom dictionary directory', () {
      final dir = Directory.systemTemp.createTempSync('jieba_dict_sql');
      addTearDown(() => dir.deleteSync(recursive: true));

      installJiebaDict(dir: dir.path);
      expect(() => db.execute(jiebaDictStatement(dir.path)), returnsNormally);
    });
  });

  group('tokenizer options', () {
    test("tokenize='simple 0' disables pinyin matching", () {
      final plain = sqlite3.openInMemory();
      addTearDown(plain.close);
      plain
        ..execute(
          "CREATE VIRTUAL TABLE t USING fts5(body, tokenize='simple 0')",
        )
        ..execute("INSERT INTO t(body) VALUES ('中文分词')");

      expect(
        plain.select('SELECT body FROM t WHERE t MATCH simple_query(?)', [
          'zhongwen',
        ]),
        isEmpty,
      );
      expect(
        plain.select('SELECT body FROM t WHERE t MATCH simple_query(?)', [
          '中文',
        ]),
        hasLength(1),
      );
    });

    test('built-in highlight() marks the original text', () {
      // The tokenizer reports byte offsets into the input, so FTS5's own
      // highlight() works on external content without simple_highlight().
      insert(['今天天气不错']);
      final marked = db.select(
        'SELECT highlight(fts, 0, ?, ?) AS h FROM fts '
        'WHERE fts MATCH simple_query(?)',
        ['[', ']', '天气'],
      );
      expect(marked.single['h'] as String, startsWith('今'));
      expect(marked.single['h'] as String, contains('天气'));
    });
  });
}
