// Bumps both packages to a new OnramperSDK for iOS release.
//
//   dart run tool/bump_ios.dart 1.6.0
//
// Reads the release's commit and xcframework asset (id, sha256) from GitHub,
// then sets the Swift package pins, the podspec's pinned download, the
// versions, the native version test, the example app and the install snippets
// in the docs, and adds CHANGELOG stubs to fill in. GITHUB_TOKEN is used if
// set.
import 'dart:convert';
import 'dart:io';

const _repo = 'https://api.github.com/repos/onramper/onramper-ios';
const _asset = 'OnramperSDK.xcframework.zip';
const _stripe = 'onramper_flutter_stripe';

Future<void> main(List<String> args) async {
  final match = args.length == 1
      ? RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(args.single)
      : null;
  if (match == null) {
    stderr.writeln('usage: dart run tool/bump_ios.dart <X.Y.Z>');
    exit(64);
  }
  final version = args.single;
  final nextPatch = '${match[1]}.${match[2]}.${int.parse(match[3]!) + 1}';
  final commit = (await _github('/commits/v$version'))['sha'] as String;
  final (id, sha) = await _releaseAsset(version);

  final revision = (
    RegExp(r'(url: "https://github.com/onramper/onramper-ios", revision: ")'
        r'[0-9a-f]{40}(")'),
    commit
  );
  _edit('ios/onramper_flutter/Package.swift', [revision]);
  _edit('$_stripe/ios/$_stripe/Package.swift', [revision]);
  _edit('ios/onramper_flutter.podspec', [
    (RegExp(r"(s\.version\s*=\s*')[^']+(')"), version),
    (RegExp(r'(ONRAMPER_SDK_VERSION=")[^"]+(")'), 'v$version'),
    (RegExp(r'(ONRAMPER_SDK_ASSET_ID=")[^"]+(")'), '$id'),
    (RegExp(r'(ONRAMPER_SDK_SHA256=")[^"]+(")'), sha),
  ]);
  final pubVersion = (RegExp(r'^(version:\s*)\S+()', multiLine: true), version);
  _edit('pubspec.yaml', [pubVersion]);
  _edit('$_stripe/pubspec.yaml', [
    pubVersion,
    (
      RegExp(r"^(  onramper_flutter: ')[^']+(')", multiLine: true),
      '>=$version <$nextPatch'
    ),
  ]);
  _edit('lib/src/onramper_client.dart', [
    (RegExp(r"(static const String wrapperVersion = ')[^']+(')"), version),
  ]);
  _edit('ios/Tests/OnramperSdkPluginTests.swift', [
    (
      RegExp(r'(XCTAssertEqual\(try plugin\.sdkVersion\(\), ")[\d.]+(")'),
      version
    ),
  ]);
  _edit('example/pubspec.yaml', [
    (RegExp(r'^(version:\s*)\S+()', multiLine: true), '$version+1'),
    (RegExp(r'^(  onramper_flutter: \^)\S+()', multiLine: true), version),
  ]);
  for (final doc in [
    'README.md',
    'doc/GETTING_STARTED.md',
    'integration-guide-flutter.md',
  ]) {
    _edit(doc, [
      (RegExp(r'(onramper_flutter(?:_stripe)?: \^)[\d.]+()'), version),
      (RegExp(r'(ref: v)[\d.]+()'), version),
    ]);
  }

  _changelogStub('CHANGELOG.md', version);
  _changelogStub('$_stripe/CHANGELOG.md', version);
  stdout.writeln('Bumped to $version (commit $commit, asset $id). Fill in the '
      'CHANGELOG.md stubs, then run flutter test.');
}

Future<Map<String, dynamic>> _github(String path) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse('$_repo$path'));
    request.headers.set('Accept', 'application/vnd.github+json');
    final token = Platform.environment['GITHUB_TOKEN'];
    if (token != null && token.isNotEmpty) {
      request.headers.set('Authorization', 'Bearer $token');
    }
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw StateError('GET $path: HTTP ${response.statusCode}');
    }
    return jsonDecode(body) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

Future<(int, String)> _releaseAsset(String version) async {
  final release = await _github('/releases/tags/v$version');
  final asset = (release['assets'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((a) => a['name'] == _asset,
          orElse: () => throw StateError('v$version has no $_asset'));
  final digest = asset['digest'] as String?;
  if (digest == null || !digest.startsWith('sha256:')) {
    throw StateError('$_asset of v$version has no sha256 digest');
  }
  return (asset['id'] as int, digest.substring('sha256:'.length));
}

void _changelogStub(String path, String version) {
  final file = File(path);
  final text = file.readAsStringSync();
  if (text.contains('\n## $version')) return;
  final at = text.indexOf('\n## ');
  file.writeAsStringSync('${text.substring(0, at + 1)}'
      '## $version — OnramperSDK for iOS $version\n\n'
      'TODO: describe the changes.\n\n'
      '${text.substring(at + 1)}');
}

/// Replaces what sits between each pattern's two groups; fails if a pattern
/// doesn't match, so a moved line can't be skipped silently.
void _edit(String path, List<(RegExp, String)> replacements) {
  final file = File(path);
  var text = file.readAsStringSync();
  for (final (pattern, value) in replacements) {
    if (!pattern.hasMatch(text)) {
      throw StateError('$path: no match for ${pattern.pattern}');
    }
    text = text.replaceAllMapped(pattern, (m) => '${m[1]}$value${m[2]}');
  }
  file.writeAsStringSync(text);
}
