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
    '1.7.0-rc.0',
    '1.7.0-rc',
    '1.7.0-beta.1',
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

  group('Release candidates', () {
    test('1.7.0-rc.1 on Core SDK 1.7.0-rc.1 passes without a matrix row',
        () async {
      passes(await validate('1.7.0-rc.1', core: '1.7.0-rc.1', matrixRow: ''));
    });

    test('1.7.0-rc.2 on a stable Core SDK 1.7.0 passes', () async {
      passes(await validate('1.7.0-rc.2', core: '1.7.0', matrixRow: ''));
    });

    test('a stable Wrapper on a Core SDK Release candidate is refused',
        () async {
      final result = await validate('1.7.0', core: '1.7.0-rc.1');
      expect(result.exitCode, isNot(0));
      expect(result.stdout, contains('Release candidate 1.7.0-rc.1'));
    });

    test('a Release candidate keeps the major.minor rule', () async {
      final result = await validate('1.7.0-rc.1', core: '1.6.1', matrixRow: '');
      expect(result.exitCode, isNot(0));
    });

    test('its CHANGELOG entry must name the Core SDK', () async {
      final result = await validate('1.7.0-rc.1',
          core: '1.7.0-rc.1',
          matrixRow: '',
          changelog: '## 1.7.0-rc.1 — Preview\n\nPreview.\n');
      expect(result.exitCode, isNot(0));
    });
  });

  Future<ProcessResult> run(String name, Map<String, String> env,
      {String? cwd}) {
    final dir =
        cwd ?? Directory.systemTemp.createTempSync('release-step-').path;
    if (cwd == null) {
      addTearDown(() => Directory(dir).deleteSync(recursive: true));
    }
    return Process.run('bash', ['-eo', 'pipefail', '-c', step(name)],
        workingDirectory: dir,
        environment: {'PATH': Platform.environment['PATH']!, ...env});
  }

  group('source_ref', () {
    for (final (ref, version) in [
      ('master', '1.6.2'),
      ('master', '1.7.0-rc.1'),
      ('release/1.3', '1.3.2'),
      ('release/1.6', '1.6.3-rc.1'),
    ]) {
      test('$version from $ref is accepted', () async {
        final result = await run(
            'Check source ref', {'VERSION': version, 'SOURCE_REF': ref});
        expect(result.exitCode, 0,
            reason: '${result.stdout}\n${result.stderr}');
      });
    }

    for (final (ref, version) in [
      ('release/1.6', '1.3.2'),
      ('release/1.3', '1.6.2'),
      ('feature/x', '1.6.2'),
      ('v1.6.1', '1.6.2'),
    ]) {
      test('$version from $ref is refused', () async {
        final result = await run(
            'Check source ref', {'VERSION': version, 'SOURCE_REF': ref});
        expect(result.exitCode, isNot(0));
      });
    }
  });

  group('pub.dev', () {
    Future<ProcessResult> refuse(String version, String ref) async {
      final dir = Directory.systemTemp.createTempSync('release-pub-');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory('${dir.path}/bin').createSync();
      final curl = File('${dir.path}/bin/curl')
        ..writeAsStringSync('#!/bin/bash\n'
            '[[ "\${@: -1}" == "https://pub.dev/api/packages/onramper_flutter" ]] || exit 2\n'
            "echo '{\"versions\":[{\"version\":\"1.1.1\"},{\"version\":\"1.3.1\"},"
            "{\"version\":\"1.6.1\"},{\"version\":\"1.7.0-rc.1\"}]}'\n");
      await Process.run('chmod', ['+x', curl.path]);
      return Process.run('bash',
          ['-eo', 'pipefail', '-c', step('Refuse if already on pub.dev')],
          workingDirectory: dir.path,
          environment: {
            'PATH': '${dir.path}/bin:${Platform.environment['PATH']}',
            'VERSION': version,
            'SOURCE_REF': ref,
          });
    }

    test('a new version from master passes', () async {
      passes(await refuse('1.6.2', 'master'));
    });

    test('a published version is refused', () async {
      expect((await refuse('1.6.1', 'master')).exitCode, isNot(0));
    });

    test('a Backport on a line from pub.dev passes', () async {
      passes(await refuse('1.3.2', 'release/1.3'));
    });

    test('a Backport on a line never on pub.dev is refused', () async {
      final result = await refuse('1.4.2', 'release/1.4');
      expect(result.exitCode, isNot(0));
      expect(result.stdout, contains("can't get a Backport"));
    });

    test('a line with only a Release candidate gets no Backport', () async {
      expect((await refuse('1.7.1', 'release/1.7')).exitCode, isNot(0));
    });
  });

  group('publish.yml on the source ref', () {
    // A repository whose master changed publish.yml after release/1.3 was cut.
    late Directory repo;
    late String master;
    Map<String, String> gitEnv() => {
          'GIT_CONFIG_GLOBAL': '/dev/null',
          'GIT_CONFIG_NOSYSTEM': '1',
          'GIT_AUTHOR_NAME': 't',
          'GIT_AUTHOR_EMAIL': 't@example.com',
          'GIT_COMMITTER_NAME': 't',
          'GIT_COMMITTER_EMAIL': 't@example.com',
        };
    String git(List<String> args) {
      final result = Process.runSync('git', args,
          workingDirectory: repo.path, environment: gitEnv());
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return (result.stdout as String).trim();
    }

    void commit(String publish) {
      File('${repo.path}/.github/workflows/publish.yml')
          .writeAsStringSync(publish);
      git(['add', '-A']);
      git(['commit', '-qm', publish]);
    }

    setUp(() {
      repo = Directory.systemTemp.createTempSync('release-repo-');
      Directory('${repo.path}/.github/workflows').createSync(recursive: true);
      git(['init', '-q', '-b', 'master']);
      commit('old\n');
      git(['branch', 'release/1.3']);
      commit('new\n');
      master = git(['rev-parse', 'HEAD']);
    });
    tearDown(() => repo.deleteSync(recursive: true));

    Future<ProcessResult> check() => run('Check publish workflow',
        {...gitEnv(), 'GITHUB_SHA': master, 'SOURCE_REF': 'release/1.3'},
        cwd: repo.path);

    test('master itself passes', () async {
      expect((await check()).exitCode, 0);
    });

    test('a release branch with the old publish.yml is refused', () async {
      git(['checkout', '-q', 'release/1.3']);
      final result = await check();
      expect(result.exitCode, isNot(0));
      expect(result.stdout, contains("differs from master's"));
    });

    test('a release branch with master\'s publish.yml passes', () async {
      git(['checkout', '-q', 'release/1.3']);
      git(['checkout', master, '--', '.github/workflows/publish.yml']);
      git(['commit', '-qm', 'Take master publish.yml']);
      expect((await check()).exitCode, 0);
    });
  });
}
