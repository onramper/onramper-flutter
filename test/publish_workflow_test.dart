import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Runs publish.yml's run blocks against a throwaway git repository.
void main() {
  final workflow = File('.github/workflows/publish.yml').readAsStringSync();
  String step(String name) {
    final body = workflow.split('      - name: $name\n').last;
    return body
        .split('        run: |\n')[1]
        .split('\n')
        .takeWhile((line) => line.isEmpty || line.startsWith('          '))
        .map((line) => line.isEmpty ? '' : line.substring(10))
        .join('\n');
  }

  final gitEnv = {
    'GIT_CONFIG_GLOBAL': '/dev/null',
    'GIT_CONFIG_NOSYSTEM': '1',
    'GIT_AUTHOR_NAME': 't',
    'GIT_AUTHOR_EMAIL': 't@example.com',
    'GIT_COMMITTER_NAME': 't',
    'GIT_COMMITTER_EMAIL': 't@example.com',
  };

  group('Verify tag is on a release branch', () {
    // origin/master and origin/release/1.3 each have a commit of their own;
    // feature has one on no release branch.
    late Directory repo;
    final commits = <String, String>{};
    String git(List<String> args) {
      final result = Process.runSync('git', args,
          workingDirectory: repo.path, environment: gitEnv);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return (result.stdout as String).trim();
    }

    String commitOn(String branch) {
      git(['checkout', '-q', branch]);
      git(['commit', '-q', '--allow-empty', '-m', branch]);
      return git(['rev-parse', 'HEAD']);
    }

    setUp(() {
      repo = Directory.systemTemp.createTempSync('publish-repo-');
      git(['init', '-q', '-b', 'master']);
      git(['commit', '-q', '--allow-empty', '-m', 'base']);
      git(['branch', 'release/1.3']);
      git(['branch', 'feature']);
      for (final branch in ['master', 'release/1.3', 'feature']) {
        commits[branch] = commitOn(branch);
      }
      for (final branch in ['master', 'release/1.3']) {
        git(['update-ref', 'refs/remotes/origin/$branch', commits[branch]!]);
      }
    });
    tearDown(() => repo.deleteSync(recursive: true));

    Future<ProcessResult> verify(String tag, String branch) => Process.run(
        'bash',
        ['-eo', 'pipefail', '-c', step('Verify tag is on a release branch')],
        workingDirectory: repo.path,
        environment: {
          ...gitEnv,
          'GITHUB_REF_NAME': tag,
          'GITHUB_SHA': commits[branch]!,
        });

    for (final (tag, branch) in [
      ('v1.6.2', 'master'),
      ('v1.7.0-rc.1', 'master'),
      ('v1.3.2', 'release/1.3'),
      ('v1.3.3-rc.1', 'release/1.3'),
    ]) {
      test('$tag on $branch passes', () async {
        final result = await verify(tag, branch);
        expect(result.exitCode, 0,
            reason: '${result.stdout}\n${result.stderr}');
      });
    }

    for (final (tag, branch) in [
      ('v1.3.2', 'feature'),
      ('v1.6.2', 'release/1.3'), // another line's branch
      ('v1.6.2', 'feature'),
    ]) {
      test('$tag on $branch is refused', () async {
        expect((await verify(tag, branch)).exitCode, isNot(0));
      });
    }
  });

  group('Choose release flags', () {
    Future<String> flags(String tag) async {
      final dir = Directory.systemTemp.createTempSync('publish-flags-');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory('${dir.path}/bin').createSync();
      final git = File('${dir.path}/bin/git')
        ..writeAsStringSync('#!/bin/bash\n'
            '[[ "\$*" == "ls-remote --tags --refs origin v*" ]] || exit 2\n'
            'for t in v1.1.1 v1.3.1 v1.3.2 v1.6.0 v1.6.1 v1.6.2 v1.7.0-rc.1; do\n'
            '  printf "0000000000000000000000000000000000000000\\trefs/tags/%s\\n" "\$t"\n'
            'done\n');
      await Process.run('chmod', ['+x', git.path]);
      final result = await Process.run(
          'bash', ['-eo', 'pipefail', '-c', step('Choose release flags')],
          workingDirectory: dir.path,
          environment: {
            'PATH': '${dir.path}/bin:${Platform.environment['PATH']}',
            'GITHUB_REF_NAME': tag,
            'GITHUB_ENV': '${dir.path}/env',
          });
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      return File('${dir.path}/env').readAsStringSync().trim();
    }

    test('the highest stable version is the latest release', () async {
      expect(await flags('v1.6.2'), 'RELEASE_FLAGS=--latest=true');
    });

    test('a Backport is not the latest release', () async {
      expect(await flags('v1.3.2'), 'RELEASE_FLAGS=--latest=false');
    });

    test('a Release candidate is a prerelease, not the latest', () async {
      expect(await flags('v1.7.0-rc.1'),
          'RELEASE_FLAGS=--prerelease --latest=false');
    });
  });
}
