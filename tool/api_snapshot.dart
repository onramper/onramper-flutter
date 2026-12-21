// Writes the Public API snapshot, api/onramper_flutter.api.json, from the
// package's public Dart API with dart_apitool.
//
//   dart pub global activate dart_apitool 0.23.2   # once
//   dart run tool/api_snapshot.dart                # regenerate
//   dart run tool/api_snapshot.dart --check        # CI: fail if stale
//
// The snapshot drops what changes from run to run or with every release
// (the temporary copy's path and the package version), so it changes only
// when the API does. The snapshot at a release tag is that version's API.
import 'dart:convert';
import 'dart:io';

const snapshotPath = 'api/onramper_flutter.api.json';

/// dart_apitool's version. CI activates the same one: another version may
/// write the snapshot differently.
const apitoolVersion = '0.23.2';

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  if (args.any((a) => a != '--check')) {
    stderr.writeln('usage: dart run tool/api_snapshot.dart [--check]');
    exit(64);
  }

  final temp = Directory.systemTemp.createTempSync('api-snapshot-');
  try {
    final raw = '${temp.path}/api.json';
    final result = await Process.run('dart', [
      'pub',
      'global',
      'run',
      'dart_apitool:main',
      'extract',
      '--input',
      '.',
      '--output',
      raw,
    ]);
    if (result.exitCode != 0 || !File(raw).existsSync()) {
      stderr
        ..write(result.stdout)
        ..write(result.stderr)
        ..writeln('dart_apitool extract failed. Install it with '
            '`dart pub global activate dart_apitool $apitoolVersion`.');
      exit(1);
    }
    final snapshot = normalize(File(raw).readAsStringSync());

    final file = File(snapshotPath);
    if (check) {
      if (!file.existsSync() || file.readAsStringSync() != snapshot) {
        stderr.writeln('$snapshotPath is stale. Run `dart run '
            'tool/api_snapshot.dart` and commit the result.');
        final fresh = File('${temp.path}/fresh.json')
          ..writeAsStringSync(snapshot);
        final diff = await Process.run(
            'git', ['diff', '--no-index', '--', file.path, fresh.path]);
        stderr.write(diff.stdout);
        exit(1);
      }
      stdout.writeln('$snapshotPath is up to date.');
      return;
    }
    file
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(snapshot);
    stdout.writeln('Wrote $snapshotPath.');
  } finally {
    temp.deleteSync(recursive: true);
  }
}

/// dart_apitool's extract output without the fields that change on every
/// run or release, pretty-printed with a trailing newline.
String normalize(String extracted) {
  final json = jsonDecode(extracted) as Map<String, dynamic>;
  (json['packageApi'] as Map<String, dynamic>)
    ..remove('packagePath')
    ..remove('packageVersion');
  return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
}
