// 同步包版本号到 pubspec.yaml 和 README 的示例 APK 链接。
//
// 用法：在 scripts/ 目录下 `dart run update_version.dart`。
//
// 3.0.0 起原生库随包源码编译，不再有 android/build.gradle、podspec 或
// 上游 release 的版本需要一并更新。

import 'dart:io';

const projectRoot = '..';
const toVersion = '3.0.0';

void main() {
  final changes = <VersionChange>[
    VersionChange(
      path: '$projectRoot/pubspec.yaml',
      pattern: RegExp(r'^version:\s+\d+\.\d+\.\d+', multiLine: true),
      replacement: 'version: $toVersion',
    ),
    VersionChange(
      path: '$projectRoot/README.md',
      pattern: RegExp(r'releases/download/v\d+\.\d+\.\d+/example\.apk'),
      replacement: 'releases/download/v$toVersion/example.apk',
    ),
  ];

  for (final change in changes) {
    final file = File(change.path);
    if (!file.existsSync()) continue;

    final content = file.readAsStringSync();
    if (!change.pattern.hasMatch(content)) continue;

    file.writeAsStringSync(
      content.replaceFirst(change.pattern, change.replacement),
    );
  }
}

class VersionChange {
  final String path;
  final RegExp pattern;
  final String replacement;

  VersionChange({
    required this.path,
    required this.pattern,
    required this.replacement,
  });
}
