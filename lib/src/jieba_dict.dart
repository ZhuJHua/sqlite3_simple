import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import 'bindings.dart';
import 'common/jieba_dict_type.dart';

/// Marker written next to an extracted dictionary so repeat calls are cheap.
const _stampName = '.sqlite3_simple_stamp';

/// Unpacks the cppjieba dictionary compiled into the native library into [dir]
/// and points the tokenizer at it. Returns the directory that was used.
///
/// cppjieba reads its dictionaries through `ifstream`, so they have to exist as
/// real files; there is no in-memory entry point to bind to. The files travel
/// inside the library as zlib streams and are written out here.
///
/// [dir] defaults to a content-addressed directory under the system temp
/// directory. **Applications should pass a persistent location** (for example
/// `path_provider`'s application support directory), because the temp
/// directory can be reclaimed by the OS.
///
/// This is deliberately synchronous, so it can run from a synchronous database
/// constructor. Unpacking writes about 5.6 MB and only happens the first time:
/// afterwards a stamp file matching the current build short-circuits it.
///
/// Call this before the first `jieba_query()`. The dictionary path is a single
/// process-wide native global and the segmenter built from it is a
/// function-local static, so **one call covers every connection, every
/// connection pool and every isolate in the process** — there is no need to
/// run `SELECT jieba_dict(...)` per connection.
String installJiebaDict({String? dir, bool overwriteWhenExist = false}) {
  final archive = _archive;
  if (archive.length < 4 || _entryCount(archive) == 0) {
    throw StateError(
      'This build of sqlite3_simple has no jieba dictionary. It was built with '
      "the user-define `jieba: false`; remove it to use jieba_query().",
    );
  }

  final fingerprint = _archiveFingerprint;
  final target = Directory(dir ?? _defaultDirFor(fingerprint));
  final stamp = File(p.join(target.path, _stampName));

  // Decompressing is ~5.6 MB of work, so only touch the archive when the
  // directory is missing or was written by a different build.
  final fresh =
      !overwriteWhenExist &&
      stamp.existsSync() &&
      stamp.readAsStringSync() == fingerprint;
  if (!fresh) {
    target.createSync(recursive: true);
    for (final entry in _unpack(archive).entries) {
      File(
        p.join(target.path, entry.key),
      ).writeAsBytesSync(entry.value, flush: true);
    }
    stamp.writeAsStringSync(fingerprint, flush: true);
  }

  _setNativeDictPath(target.path);
  return target.path;
}

/// The directory [installJiebaDict] would use by default, without writing
/// anything.
String defaultJiebaDictDir() => _defaultDirFor(_archiveFingerprint);

/// The archive never changes within a process, so copying it out of the
/// library and checksumming it is worth doing once.
final Uint8List _archive = jiebaArchiveBytes();
final String _archiveFingerprint = _fingerprint(_archive);

/// The statement that points the tokenizer at [dir], for callers that would
/// rather drive it through SQL than through [installJiebaDict].
String jiebaDictStatement(String dir) =>
    "SELECT jieba_dict('${dir.replaceAll("'", "''")}');";

void _setNativeDictPath(String dir) {
  final native = dir.toNativeUtf8();
  try {
    if (setJiebaDictPath(native.cast()) == 0) {
      throw StateError('Failed to set the jieba dictionary path to "$dir".');
    }
  } finally {
    calloc.free(native);
  }
}

String _defaultDirFor(String fingerprint) =>
    p.join(Directory.systemTemp.path, 'sqlite3_simple', 'jieba-$fingerprint');

int _entryCount(Uint8List archive) =>
    ByteData.sublistView(archive).getUint32(0, Endian.little);

/// Cheap, stable identity for an archive: length plus an FNV-1a checksum. Good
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
