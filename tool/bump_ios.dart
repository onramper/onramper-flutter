// Bumps the plugin to a new OnramperSDK for iOS release.
//
//   dart run tool/bump_ios.dart 1.4.1
//
// Reads the release's xcframework asset id and sha256 from GitHub, then sets
// the plugin version, the podspec's pinned download, the native version test,
// the example app and the install snippets in the docs to that version, and
// adds a CHANGELOG stub to fill in. GITHUB_TOKEN is used if set.
import 'dart:convert';
import 'dart:io';

const _asset = 'OnramperSDK.xcframework.zip';

Future<void> main(List<String> args) async {
  if (args.length != 1 || !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(args.single)) {
    stderr.writeln('usage: dart run tool/bump_ios.dart <X.Y.Z>');
    exit(64);
  }
  final version = args.single;
  final (id, sha) = await _releaseAsset(version);

  _edit('ios/onramper_flutter.podspec', [
    (RegExp(r"(s\.version\s*=\s*')[^']+(')"), version),
    (RegExp(r'(ONRAMPER_SDK_VERSION=")[^"]+(")'), 'v$version'),
    (RegExp(r'(ONRAMPER_SDK_ASSET_ID=")[^"]+(")'), '$id'),
    (RegExp(r'(ONRAMPER_SDK_SHA256=")[^"]+(")'), sha),
  ]);
  _edit('pubspec.yaml', [
    (RegExp(r'^(version:\s*)\S+()', multiLine: true), version),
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
      (RegExp(r'(onramper_flutter: \^)[\d.]+()'), version),
      (RegExp(r'(ref: v)[\d.]+()'), version),
    ]);
  }

  final changelog = File('CHANGELOG.md');
  final text = changelog.readAsStringSync();
  if (!text.contains('\n## $version ')) {
    final at = text.indexOf('\n## ');
    changelog.writeAsStringSync('${text.substring(0, at + 1)}'
        '## $version — Parity with OnramperSDK for iOS $version\n\n'
        'TODO: describe the changes.\n\n'
        '${text.substring(at + 1)}');
  }
  stdout.writeln('Bumped to $version (asset $id). Fill in CHANGELOG.md, then '
      'run flutter test.');
}

Future<(int, String)> _releaseAsset(String version) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(
        'https://api.github.com/repos/onramper/onramper-ios/releases/tags/v$version'));
    request.headers.set('Accept', 'application/vnd.github+json');
    final token = Platform.environment['GITHUB_TOKEN'];
    if (token != null && token.isNotEmpty) {
      request.headers.set('Authorization', 'Bearer $token');
    }
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw StateError('onramper-ios v$version: HTTP ${response.statusCode}');
    }
    final assets = (jsonDecode(body) as Map<String, dynamic>)['assets'] as List;
    final asset = assets.cast<Map<String, dynamic>>().firstWhere(
        (a) => a['name'] == _asset,
        orElse: () => throw StateError('v$version has no $_asset'));
    final digest = asset['digest'] as String?;
    if (digest == null || !digest.startsWith('sha256:')) {
      throw StateError('$_asset of v$version has no sha256 digest');
    }
    return (asset['id'] as int, digest.substring('sha256:'.length));
  } finally {
    client.close();
  }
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
