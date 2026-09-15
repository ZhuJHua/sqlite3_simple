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

  tearDown(() => db.dispose());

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
    test('saveJiebaDict unpacks the embedded dictionary', () async {
      final dir = Directory.systemTemp.createTempSync('jieba_dict_test');
      addTearDown(() => dir.deleteSync(recursive: true));

      final statement = await saveJiebaDict(dir: dir.path);
      expect(statement, "SELECT jieba_dict('${dir.path}');");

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

    test('jieba_query segments Chinese text', () async {
      db.execute(await saveJiebaDict());
      insert(['我来到北京清华大学']);

      final hits = db
          .select('SELECT body FROM fts WHERE fts MATCH jieba_query(?)', [
            '清华大学',
          ])
          .map((row) => row['body'] as String)
          .toList();
      expect(hits, ['我来到北京清华大学']);
    });

    test('saveJiebaDict is a no-op once the stamp is present', () async {
      final dir = Directory.systemTemp.createTempSync('jieba_dict_stamp');
      addTearDown(() => dir.deleteSync(recursive: true));

      await saveJiebaDict(dir: dir.path);
      final dict = File('${dir.path}/jieba.dict.utf8');
      final before = dict.statSync().modified;

      await saveJiebaDict(dir: dir.path);
      expect(dict.statSync().modified, before);
    });
  });
}
