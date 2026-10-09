import 'dart:ffi';
import 'dart:typed_data';

typedef _InitNative =
    Int32 Function(Pointer<Void>, Pointer<Pointer<Char>>, Pointer<Void>);

/// Entry point of the `simple` SQLite extension, re-exported by
/// `src/export_shim.cc` so that it is in the dynamic library's export table on
/// every platform (MSVC exports nothing by default).
@Native<_InitNative>(symbol: 'sqlite3_simple_entry')
external int _sqlite3SimpleEntry(
  Pointer<Void> db,
  Pointer<Pointer<Char>> pzErrMsg,
  Pointer<Void> pApi,
);

/// Address of the extension entry point, as `sqlite3_auto_extension` wants it.
Pointer<Void> simpleInitAddress() =>
    Native.addressOf<NativeFunction<_InitNative>>(_sqlite3SimpleEntry).cast();

/// Registers the tokenizer on an open connection; see
/// `sqlite3_simple_register_tokenizer` in `src/export_shim.cc`. Returns a
/// SQLite result code.
@Native<Int Function(Pointer<Void>)>(
  symbol: 'sqlite3_simple_register_tokenizer',
)
external int registerTokenizer(Pointer<Void> db);

@Native<Pointer<Uint8> Function()>(symbol: 'sqlite3_simple_jieba_blob')
external Pointer<Uint8> _jiebaBlob();

@Native<UnsignedLong Function()>(symbol: 'sqlite3_simple_jieba_blob_size')
external int _jiebaBlobSize();

/// Points the tokenizer at a directory of cppjieba dictionaries. Returns 0 if
/// the path is empty or this build has no jieba support.
@Native<Int Function(Pointer<Char>)>(
  symbol: 'sqlite3_simple_set_jieba_dict_path',
)
external int setJiebaDictPath(Pointer<Char> path);

/// Copies the zlib-compressed cppjieba dictionary archive built into the
/// library. Empty when the package was built with `jieba: false`.
///
/// See `src/export_shim.cc` for the layout.
Uint8List jiebaArchiveBytes() {
  final length = _jiebaBlobSize();
  if (length == 0) return Uint8List(0);
  return Uint8List.fromList(_jiebaBlob().asTypedList(length));
}
