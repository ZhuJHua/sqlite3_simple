import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'bindings.dart';
import 'common/jieba_dict_type.dart';

/// Marker written next to an extracted dictionary so repeat calls are cheap.
const _stampName = '.sqlite3_simple_stamp';

/// Unpacks the cppjieba dictionary that is compiled into the native library
/// and returns the statement that points the tokenizer at it:
/// `SELECT jieba_dict('<dir>');`
///
/// cppjieba reads its dictionaries through `ifstream`, so they have to exist as
/// real files; there is no in-memory entry point to bind to. The files are
/// carried inside the library as zlib streams and written out here on first
/// use.
///
/// [dir] defaults to a content-addressed directory under the system temp
/// directory. Flutter applications should pass a persistent location instead
/// (for example `path_provider`'s application support directory), because the
/// temp directory can be reclaimed by the OS.
///
/// Execute the returned statement on the connection *before* the first
/// `jieba_query()`: the tokenizer builds its `cppjieba::Jieba` lazily on first
/// use and aborts the process if the dictionary path is not set by then.
Future<String> saveJiebaDict({
  String? dir,
  bool overwriteWhenExist = false,
}) async {
  final archive = jiebaArchiveBytes();
  final entries = _unpack(archive);
  if (entries.isEmpty) {
    throw StateError(
      'This build of sqlite3_simple has no jieba dictionary. It was built with '
      "the user-define `jieba: false`; remove it to use jieba_query().",
    );
  }

  final target = Directory(dir ?? _defaultDir(archive));
  final stamp = File(p.join(target.path, _stampName));

  if (!overwriteWhenExist && stamp.existsSync()) {
    return _statementFor(target.path);
  }

  await target.create(recursive: true);
  await Future.wait([
    for (final entry in entries.entries)
      File(
        p.join(target.path, entry.key),
      ).writeAsBytes(entry.value, flush: true),
  ]);
  await stamp.writeAsString(_fingerprint(archive), flush: true);

  return _statementFor(target.path);
}

/// The directory [saveJiebaDict] would use for the current build, without
/// writing anything.
String defaultJiebaDictDir() => _defaultDir(jiebaArchiveBytes());

String _statementFor(String dir) =>
    "SELECT jieba_dict('${dir.replaceAll("'", "''")}');";

String _defaultDir(Uint8List archive) => p.join(
  Directory.systemTemp.path,
  'sqlite3_simple',
  'jieba-${_fingerprint(archive)}',
);

/// Cheap, stable identity for an archive: length plus a rolling checksum. Good
/// enough to tell two builds apart without pulling in `package:crypto`.
String _fingerprint(Uint8List archive) {
  var hash = 0x811c9dc5;
  for (final byte in archive) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return '${archive.length.toRadixString(16)}-${hash.toRadixString(16)}';
}

/// Parses the archive laid out by `src/export_shim.cc`.
Map<String, Uint8List> _unpack(Uint8List archive) {
  if (archive.length < 4) return const {};
  final view = ByteData.sublistView(archive);
  var offset = 0;

  int readU32() {
    final value = view.getUint32(offset, Endian.little);
    offset += 4;
    return value;
  }

  final count = readU32();
  final result = <String, Uint8List>{};
  for (var i = 0; i < count; i++) {
    final nameLength = readU32();
    final name = ascii.decode(
      Uint8List.sublistView(archive, offset, offset + nameLength),
    );
    offset += nameLength;

    final dataLength = readU32();
    final compressed = Uint8List.sublistView(
      archive,
      offset,
      offset + dataLength,
    );
    offset += dataLength;

    // Guard against a mismatch between the archive and JiebaDictType, which
    // would otherwise surface as a cppjieba abort deep inside the tokenizer.
    if (!JiebaDictType.byFilename.containsKey(name)) {
      throw StateError('Unexpected file in embedded jieba archive: $name');
    }
    result[name] = Uint8List.fromList(zlib.decode(compressed));
  }
  return result;
}
