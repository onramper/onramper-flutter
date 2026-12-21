import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Execute the actual workflow run blocks against disposable release files.
// curl and git are replaced so these tests cannot access or publish to a
// service. Each Core SDK tag is annotated: its own object, then its commit.
const _tagObject = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _tagCommit = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _bundles =
    'Bundles [OnramperSDK](https://github.com/onramper/onramper-ios)';

void main() {
  final workflow = File('.github/workflows/release.yml').readAsStringSync();
  String step(String name) {
    final body = workflow.split('      - name: $name\n').last;
    return body
        .split('        run: |\n')[1]
        .split('\n')
        .takeWhile((line) => line.isEmpty || line.startsWith('          '))
        .map((line) => line.isEmpty ? '' : line.substring(10))
        .join('\n');
  }

  /// Runs the release's version checks for Wrapper [version] embedding Core
  /// SDK [core], with every file consistent unless overridden.
  Future<ProcessResult> validate(String version,
      {String core = '1.6.1',
      String? podVersion,
      String? changelog,
      String? matrixRow,
      String revision = _tagCommit}) async {
    final fixture = Directory.systemTemp.createTempSync('release-validation-');
    addTearDown(() => fixture.deleteSync(recursive: true));
    Directory('${fixture.path}/ios/onramper_flutter')
        .createSync(recursive: true);
    Directory('${fixture.path}/bin').createSync();
    File('${fixture.path}/pubspec.yaml')
        .writeAsStringSync('version: $version\n');
    File('${fixture.path}/ios/onramper_flutter.podspec').writeAsStringSync(
      "  s.version          = '${podVersion ?? version}'\n"
      "  s.platform         = :ios, '16.0'\n"
      '    ONRAMPER_SDK_VERSION="v$core"\n',
    );
    File('${fixture.path}/ios/onramper_flutter/Package.swift')
        .writeAsStringSync(
            '.package(url: "https://github.com/onramper/onramper-ios", '
            'revision: "$revision"),\n');
    File('${fixture.path}/CHANGELOG.md').writeAsStringSync(changelog ??
        '## $version — Release\n\n$_bundles **v$core**.\n\n'
            '## 1.0.0 — Older\n\n$_bundles **v1.0.0**.\n');
    File('${fixture.path}/README.md').writeAsStringSync(
        '| Wrapper version | Core SDK version | iOS minimum | Headless API | Stripe iOS SDK |\n'
        '| -- | -- | -- | -- | -- |\n'
        '${matrixRow ?? '| $version | $core | 16.0 | v1 | — |'}\n');
    final git = File('${fixture.path}/bin/git')
      ..writeAsStringSync('#!/bin/bash\n'
          '[[ "\$1 \$2" == "ls-remote https://github.com/onramper/onramper-ios" ]] || exit 2\n'
          '[[ "\$*" == *refs/tags/v$core* ]] || exit 0\n'
          'printf "$_tagObject\\trefs/tags/v$core\\n$_tagCommit\\trefs/tags/v$core^{}\\n"\n');
    await Process.run('chmod', ['+x', git.path]);
    final curl = File('${fixture.path}/bin/curl')
      ..writeAsStringSync('#!/bin/bash\n'
          '[[ "\${@: -1}" == "https://github.com/onramper/onramper-ios/releases/download/v$core/OnramperSDK.xcframework.zip" ]]\n');
    await Process.run('chmod', ['+x', curl.path]);
    return Process.run(
      'bash',
      [
        '-e',
        '-c',
        [
          step('Validate version format'),
          step('Verify versions match'),
          step('Verify iOS release exists'),
        ].map((script) => '(\n$script\n)').join('\n'),
      ],
      workingDirectory: fixture.path,
      environment: {
        'VERSION': version,
        'PATH': '${fixture.path}/bin:${Platform.environment['PATH']}',
      },
    );
  }

  void passes(ProcessResult result) =>
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');

  test('Wrapper 1.6.1 on Core SDK 1.6.1 passes', () async {
    passes(await validate('1.6.1'));
  });

  test('Wrapper-only 1.6.2 on Core SDK 1.6.1 passes', () async {
    passes(await validate('1.6.2'));
  });

  test('Wrapper 1.6.3 on Core SDK 1.6.2 passes', () async {
    passes(await validate('1.6.3', core: '1.6.2'));
  });

  for (final (version, core) in [
    ('1.7.0', '1.6.1'),
    ('2.6.1', '1.6.1'),
    ('1.6.0', '1.6.1'),
  ]) {
    test('Wrapper $version on Core SDK $core is refused', () async {
      final result = await validate(version, core: core);
      expect(result.exitCode, isNot(0));
      expect(result.stdout, contains('Core SDK $core'));
    });
  }

  test('the podspec version must be the Wrapper version', () async {
    final result = await validate('1.6.2', podVersion: '1.6.1');
    expect(result.exitCode, isNot(0));
    expect(result.stdout, contains('podspec s.version is 1.6.1'));
  });

  test('the release needs its own CHANGELOG entry', () async {
    final result = await validate('1.6.2',
        changelog: '## 1.6.1 — Release\n\n$_bundles **v1.6.1**.\n');
    expect(result.exitCode, isNot(0));
    expect(result.stdout, contains("no '## 1.6.2' section"));
  });

  test('the CHANGELOG entry must name the Core SDK', () async {
    final result = await validate('1.6.2',
        changelog: '## 1.6.2 — Fix\n\nA fix.\n\n'
            '## 1.6.1 — Release\n\n$_bundles **v1.6.1**.\n');
    expect(result.exitCode, isNot(0));
    expect(result.stdout, contains('must name the Core SDK'));
  });

  test('the Compatibility matrix needs a row for the release', () async {
    final result =
        await validate('1.6.2', matrixRow: '| 1.6.1 | 1.6.1 | 16.0 | v1 | — |');
    expect(result.exitCode, isNot(0));
    expect(result.stdout, contains('Compatibility matrix'));
  });

  test('the Compatibility matrix row must name the Core SDK', () async {
    final result =
        await validate('1.6.2', matrixRow: '| 1.6.2 | 1.6.2 | 16.0 | v1 | — |');
    expect(result.exitCode, isNot(0));
  });

  for (final version in [
    '1.6.1+1',
    '1.6.1+',
    '1.6.1.1',
    '01.6.1',
    '1.6',
    '1.7.0-rc.1',
  ]) {
    test('release rejects unsupported version $version', () async {
      final result = await validate(version);
      expect(result.exitCode, isNot(0));
    });
  }

  test('release fails when the Swift package pins another commit', () async {
    final result = await validate('1.6.1', revision: _tagObject);
    expect(result.exitCode, isNot(0));
    expect(result.stdout, contains("doesn't pin onramper-ios v1.6.1"));
  });
}
