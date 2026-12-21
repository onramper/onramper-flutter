import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/api_snapshot.dart' as snapshot;

// Runs the api workflow's run blocks against disposable files. curl and dart
// are replaced, so these tests reach neither pub.dev nor dart_apitool.
const _published = [
  '1.1.1',
  '1.1.2',
  '1.3.1',
  '1.6.0',
  '1.6.1',
  '1.7.0-rc.1',
];

void main() {
  final workflow = File('.github/workflows/api.yml').readAsStringSync();
  String step(String name) {
    final body = workflow.split('      - name: $name\n').last;
    return body
        .split('        run: |\n')[1]
        .split('\n')
        .takeWhile((line) => line.isEmpty || line.startsWith('          '))
        .map((line) => line.isEmpty ? '' : line.substring(10))
        .join('\n');
  }

  Directory fixture() {
    final dir = Directory.systemTemp.createTempSync('api-workflow-');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/bin').createSync();
    Directory('${dir.path}/tmp').createSync();
    return dir;
  }

  void script(Directory dir, String name, String body) {
    final file = File('${dir.path}/bin/$name')
      ..writeAsStringSync('#!/bin/bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  Map<String, String> env(Directory dir,
          [Map<String, String> extra = const {}]) =>
      {
        'PATH': '${dir.path}/bin:${Platform.environment['PATH']}',
        'GITHUB_ENV': '${dir.path}/github_env',
        'GITHUB_STEP_SUMMARY': '${dir.path}/summary',
        'RUNNER_TEMP': '${dir.path}/tmp',
        ...extra,
      };

  Future<(ProcessResult, String)> baseline(String version,
      {bool pubDevDown = false}) async {
    final dir = fixture();
    File('${dir.path}/pubspec.yaml').writeAsStringSync('version: $version\n');
    final versions = jsonEncode({
      'versions': [
        for (final v in _published) {'version': v}
      ]
    });
    script(
        dir,
        'curl',
        pubDevDown
            ? 'exit 22'
            : '[[ "\${@: -1}" == "https://pub.dev/api/packages/onramper_flutter" ]] || exit 2\n'
                "echo '$versions'");
    final result = await Process.run(
        'bash', ['-eo', 'pipefail', '-c', step('Pick the baseline')],
        workingDirectory: dir.path, environment: env(dir));
    final githubEnv = File('${dir.path}/github_env');
    final picked = githubEnv.existsSync()
        ? RegExp(r'^BASELINE=(.*)$', multiLine: true)
                .firstMatch(githubEnv.readAsStringSync())
                ?.group(1) ??
            ''
        : '';
    return (result, picked);
  }

  for (final (version, expected) in [
    ('1.6.1', '1.6.1'), // unreleased changes on the current version
    ('1.6.2', '1.6.1'), // next patch of the line
    ('1.7.0', '1.6.1'), // new minor: the previous line's last release
    ('1.7.0-rc.2', '1.6.1'), // a Release candidate compares with stable only
    ('1.3.2', '1.3.1'), // Backport on release/1.3
    ('2.0.0', '1.6.1'),
  ]) {
    test('version $version compares with $expected', () async {
      final (result, picked) = await baseline(version);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(picked, expected);
    });
  }

  test('a version below every release has no baseline', () async {
    final (result, picked) = await baseline('1.0.0');
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    expect(picked, isEmpty);
  });

  test('an unreachable pub.dev fails instead of skipping', () async {
    final (result, _) = await baseline('1.6.2', pubDevDown: true);
    expect(result.exitCode, isNot(0));
  });

  Future<ProcessResult> gate(
      {required bool? success,
      bool approved = false,
      bool unchanged = false,
      String base = '1.6.1'}) async {
    final dir = fixture();
    // The two report shapes dart_apitool 0.23.2 writes.
    final report = jsonEncode({
      'version': {'success': success, 'needed': '2.0.0'},
      'report': unchanged
          ? {'noChangesDetected': true}
          : {
              'breakingChanges': {
                'label': 'BREAKING CHANGES',
                'children': [
                  {
                    'label': 'Class OnramperClient',
                    'children': [
                      {
                        'changeDescription': 'Method "signOut" removed',
                        'changeCode': 'CE01',
                      }
                    ]
                  }
                ]
              }
            }
    });
    // Writes the report where --report-file-path asks, unless success is null
    // (dart_apitool failed to produce one).
    script(
        dir,
        'dart',
        '[[ "\$*" == *"--old pub://onramper_flutter/$base --new ."* ]] || exit 2\n'
            '[[ "\$*" == *--version-check-mode=onlyBreakingChanges* ]] || exit 2\n'
            'while [ \$# -gt 0 ]; do [ "\$1" = --report-file-path ] && OUT="\$2"; shift; done\n'
            '${success == null ? 'exit 0' : "echo '$report' > \"\$OUT\""}');
    return Process.run(
        'bash', ['-eo', 'pipefail', '-c', step('Check for breaking changes')],
        workingDirectory: dir.path,
        environment: env(dir, {'BASELINE': base, 'APPROVED': '$approved'}));
  }

  test('no breaking change passes', () async {
    final result = await gate(success: true);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  test('an unchanged API passes', () async {
    final result = await gate(success: true, unchanged: true);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    expect(result.stdout, contains('No public API changes.'));
  });

  test('a breaking change fails and names the change', () async {
    final result = await gate(success: false);
    expect(result.exitCode, isNot(0));
    expect(result.stdout, contains('Method "signOut" removed (CE01)'));
    expect(result.stdout, contains('sdk-api-break-approved'));
  });

  test('sdk-api-break-approved lets a breaking change pass', () async {
    final result = await gate(success: false, approved: true);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  test('a missing report fails even when approved', () async {
    final result = await gate(success: null, approved: true);
    expect(result.exitCode, isNot(0));
  });

  test('without a baseline there is nothing to check', () async {
    final result = await gate(success: false, base: '');
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  test('the snapshot drops the temporary path and the version', () {
    final normalized = snapshot.normalize(jsonEncode({
      'version': 3,
      'packageApi': {
        'packageName': 'onramper_flutter',
        'packageVersion': '1.6.1',
        'packagePath': '/tmp/xyz',
      },
    }));
    expect(normalized, isNot(contains('packagePath')));
    expect(normalized, isNot(contains('packageVersion')));
    expect(normalized, endsWith('}\n'));
  });

  test('the workflow and the tool use the same dart_apitool', () {
    expect(workflow,
        contains("DART_APITOOL_VERSION: '${snapshot.apitoolVersion}'"));
  });
}
