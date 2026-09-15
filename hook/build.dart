import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';
import 'package:sqlite3_simple/src/hook/embedded_sources.dart';

/// Source files of the vendored `simple` extension, relative to `src/simple/`.
const _simpleSources = [
  'pinyin.cc',
  'simple_highlight.cc',
  'simple_tokenizer.cc',
  'entry.cc',
];

void main(List<String> args) async {
  await build(args, (input, output) async {
    // Reading input.config.code throws when buildCodeAssets is false.
    if (!input.config.buildCodeAssets) return;

    // cppjieba's dictionary adds ~2 MB to the library. Consumers that only
    // need the `simple` tokenizer and pinyin search can drop it with:
    //   hooks:
    //     user_defines:
    //       sqlite3_simple:
    //         jieba: false
    final withJieba = input.userDefines['jieba'] as bool? ?? true;

    final packageRoot = input.packageRoot;
    final outputDir = Directory.fromUri(input.outputDirectory);

    final pinyinResource = await writePinyinResource(
      pinyinTable: File.fromUri(packageRoot.resolve('src/data/zdic.txt')),
      outputDir: outputDir,
    );
    final jiebaArchive = await writeJiebaArchive(
      dictDir: Directory.fromUri(packageRoot.resolve('src/data/jieba/')),
      outputDir: outputDir,
      names: withJieba ? jiebaDictFiles : const [],
    );

    await CLibrary(
      name: 'sqlite3_simple',
      packageName: input.packageName,
      assetName: 'src/bindings.dart',
      language: Language.cpp,
      std: 'c++14',
      sources: [
        for (final source in _simpleSources)
          packageRoot.resolve('src/simple/$source').toFilePath(),
        packageRoot.resolve('src/export_shim.cc').toFilePath(),
        pinyinResource.path,
        jiebaArchive.path,
      ],
      forcedIncludes: [
        packageRoot.resolve('src/compat/missing_includes.h').toFilePath(),
      ],
      includes: [
        packageRoot.resolve('src/simple/').toFilePath(),
        packageRoot.resolve('src/sqlite/').toFilePath(),
        packageRoot.resolve('src/cmrc/').toFilePath(),
        packageRoot.resolve('src/cppjieba/include/').toFilePath(),
        packageRoot.resolve('src/cppjieba/deps/').toFilePath(),
      ],
      defines: {if (withJieba) 'USE_JIEBA': '1'},
      // On Android libm is a separate shared object — unlike glibc, where the
      // math symbols live in libc. cppjieba's IDF math pulls in `log`, and
      // without this the reference stays undefined: the link still succeeds
      // (Android does not pass -Wl,--no-undefined for shared libraries by
      // default) and dlopen fails at startup with
      // `cannot locate symbol "log"`. package:sqlite3's hook links it for the
      // same reason.
      libraries: input.config.code.targetOS == OS.android
          ? const ['m']
          : const [],
      // native_toolchain_c defaults Android to c++_shared, which expects
      // libc++_shared.so to be in the APK. This package has no Gradle module
      // to contribute it, and the library's only boundary is the C ABI of
      // sqlite3_simple_entry, so static libc++ is both safe and self-contained.
      // Other targets keep their defaults: libc++/libstdc++ are system
      // libraries there.
      cppLinkStdLib: input.config.code.targetOS == OS.android
          ? 'c++_static'
          : null,
      flags: [
        // The vendored sources are compiled as-is; upstream's CMake silences
        // warnings the same way (add_definitions(-w)). Without this every
        // build prints pages of deprecation notices from limonp.
        if (input.config.code.targetOS == OS.windows) '/w' else '-w',
        // Turn an unresolved symbol into a link error instead of a dlopen
        // failure at startup. This is what would have caught the missing libm
        // above at build time.
        if (input.config.code.targetOS == OS.android) '-Wl,--no-undefined',
        if (input.config.code.targetOS case OS.iOS || OS.macOS) ...[
          // clang would otherwise bake in the temporary directory that
          // native_toolchain_c compiles in, which hurts reproducibility.
          '-install_name',
          '@rpath/libsqlite3_simple.dylib',
        ],
      ],
    ).build(
      input: input,
      output: output,
      // CLibrary.build() flips both of these to static + ToLinkHook when
      // input.config.linkingEnabled is true, which is the case for Flutter
      // release builds. That would emit a .a routed to a link hook this
      // package does not have, and the build fails validation.
      //
      // Pinning them keeps every build mode on the one shape that is actually
      // tested: a bundled dynamic library. Static linking would also put the
      // extension entry point at the mercy of tree shaking — and a dropped
      // symbol here does not degrade, it makes CREATE VIRTUAL TABLE fail.
      routing: const [ToAppBundle()],
      linkModePreference: LinkModePreference.dynamic,
    );

    // native_toolchain_c only tracks the files it is handed, so without this
    // the hook would happily reuse a stale library after a header or the
    // embedded data changes.
    output.dependencies.addAll([
      for (final entry in Directory.fromUri(
        packageRoot.resolve('src/'),
      ).listSync(recursive: true).whereType<File>())
        entry.uri,
    ]);
  });
}
