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

  group('query builders', () {
    // README 里那张对照表的可执行版本。simple_query 和 jieba_query 对拉丁
    // 字母段产出的串必须逐字相同，只有汉字段不同 —— 这是「jieba_query 是
    // simple_query 的严格改进版」这个结论成立的前提。
    String simple(String q) =>
        db.select('SELECT simple_query(?) AS v', [q]).single['v'] as String;
    String jieba(String q) =>
        db.select('SELECT jieba_query(?) AS v', [q]).single['v'] as String;

    setUp(() {
      installJiebaDict();
      db.select("SELECT jieba_query('预热')");
    });

    test('latin input produces identical output', () {
      for (final q in ['pingguo', 'pg', 'zhongwen']) {
        expect(jieba(q), simple(q), reason: q);
      }
    });

    test('jieba_query keeps Han words whole, simple_query splits per char', () {
      expect(simple('苹果'), '"苹" AND "果"');
      expect(jieba('苹果'), '"苹果"');
      expect(simple('清华大学'), '"清" AND "华" AND "大" AND "学"');
      expect(jieba('清华大学'), '"清华大学"');
    });

    test('mixed input splits on the Han segment only', () {
      final s = simple('Jieba分词');
      final j = jieba('Jieba分词');
      expect(s, endsWith('"分" AND "词"'));
      expect(j, endsWith('"分词"'));
      // 拉丁部分一致
      expect(s.split(' AND ').first, j.split(' AND ').first);
    });
  });

  group('pinyin query boundaries', () {
    // 一个连续拉丁串只会整串当首字母、或整串切音节，两者不能混用。
    // README 的「拼音查询的边界」一节记录了这个行为和绕法。
    setUp(() => insert(['西湖边散步']));

    int hits(String query) =>
        db.select(
              'SELECT count(*) AS n FROM fts WHERE fts MATCH simple_query(?)',
              [query],
            ).single['n']
            as int;

    test('all-initials and all-syllable forms both match', () {
      expect(hits('xihu'), 1, reason: '全拼');
      expect(hits('xhbsb'), 1, reason: '五个首字母');
      expect(hits('xihubiansanbu'), 1, reason: '完整音节切分');
    });

    test('mixing the two forms inside one latin run does not match', () {
      expect(hits('xhbsanbu'), 0);
    });

    test('splitting the forms with a space does match', () {
      expect(hits('xh sanbu'), 1);
      expect(hits('xihu sb'), 1);
      expect(hits('西湖 sanbu'), 1);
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

  group('encrypted connections', () {
    const key =
        "x'000102030405060708090a0b0c0d0e0f"
        "101112131415161718191a1b1c1d1e1f'";

    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('simple_enc'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('this test build is SQLCipher', () {
      final mem = sqlite3.openInMemory();
      addTearDown(mem.close);
      expect(mem.select('PRAGMA cipher_version'), isNotEmpty);
    });

    test('an unkeyed open succeeds and the SQL functions are present', () {
      final path = '${dir.path}/enc.db';
      final writer = sqlite3.open(path);
      writer
        ..execute('PRAGMA key = "$key"')
        ..execute('CREATE TABLE t(x)')
        ..close();

      // Auto extensions ran before any PRAGMA key could; without the
      // tolerance in sqlite3_simple_entry this open throws.
      final enc = sqlite3.open(path);
      addTearDown(enc.close);
      enc.execute('PRAGMA key = "$key"');
      expect(
        enc.select('SELECT simple_query(?) AS q', ['中文']).single['q'],
        isNotEmpty,
      );
    });

    test('registerSimpleTokenizer after PRAGMA key enables the tokenizer', () {
      final path = '${dir.path}/enc.db';
      sqlite3.open(path)
        ..execute('PRAGMA key = "$key"')
        ..execute('CREATE TABLE seed(x)')
        ..close();

      final enc = sqlite3.open(path);
      addTearDown(enc.close);
      enc.execute('PRAGMA key = "$key"');

      expect(
        () => enc.execute(
          "CREATE VIRTUAL TABLE t USING fts5(body, tokenize='simple')",
        ),
        throwsA(
          isA<SqliteException>().having(
            (e) => e.message,
            'message',
            contains('no such tokenizer'),
          ),
        ),
      );

      registerSimpleTokenizer(enc);
      enc
        ..execute("CREATE VIRTUAL TABLE t USING fts5(body, tokenize='simple')")
        ..execute("INSERT INTO t(body) VALUES ('中文分词')");
      expect(
        enc.select('SELECT body FROM t WHERE t MATCH simple_query(?)', [
          'zhongwen',
        ]),
        hasLength(1),
      );
      expect(
        enc.select('SELECT simple_highlight(t, 0, ?, ?) AS h FROM t', [
          '[',
          ']',
        ]),
        hasLength(1),
      );
    });

    test('registering twice on one connection is harmless', () {
      registerSimpleTokenizer(db);
      insert(['今天天气不错']);
      expect(search('天气'), ['今天天气不错']);
    });
  });
}
