// Embeds a new OnramperSDK for iOS (Core SDK) release.
//
//   dart run tool/bump_ios.dart 1.6.2 [--wrapper 1.6.3] [--headless-api "v1"]
//   dart run tool/bump_ios.dart 1.7.0-rc.1      # a Core SDK Release candidate
//
// Reads the release's commit and xcframework asset (id, sha256) from GitHub,
// then pins them in the Swift package and the podspec, sets the native version
// test, and sets the Wrapper version: the Core SDK's version on a new Release
// line, otherwise the next patch (see tool/versions.dart), unless --wrapper
// names it. Adds a CHANGELOG stub naming the Core SDK and the README
// Compatibility matrix row (none for a Release candidate); the row's Headless
// API cell is the Release line's latest row's (or the newest row's) unless
// --headless-api names it, its Stripe cell is the onramper-ios release's pin.
// GITHUB_TOKEN is used if set.
import 'dart:convert';
import 'dart:io';

import 'versions.dart';

const _repo = 'https://api.github.com/repos/onramper/onramper-ios';
const _asset = 'OnramperSDK.xcframework.zip';

Future<void> main(List<String> args) async {
  final rest = positional(args);
  if (rest.length != 1 || parseVersion(rest.single) == null) {
    stderr.writeln('usage: dart run tool/bump_ios.dart <X.Y.Z[-rc.N]> '
        '[--wrapper X.Y.Z[-rc.N]] [--headless-api "v1"]');
    exit(64);
  }
  final core = rest.single;
  final wrapper =
      option(args, 'wrapper') ?? nextWrapperForCore(wrapperVersion(), core);
  final error = versionPairError(wrapper, core);
  if (error != null) {
    stderr.writeln(error);
    exit(64);
  }

  final commit = (await _github('/commits/v$core'))['sha'] as String;
  final (id, sha) = await _releaseAsset(core);
  final stripe = await _stripePin(commit);

  edit('ios/onramper_flutter/Package.swift', [
    (
      RegExp(r'(url: "https://github.com/onramper/onramper-ios", revision: ")'
          r'[0-9a-f]{40}(")'),
      commit
    ),
  ]);
  edit('ios/onramper_flutter.podspec', [
    (RegExp(r'(ONRAMPER_SDK_VERSION=")[^"]+(")'), 'v$core'),
    (RegExp(r'(ONRAMPER_SDK_ASSET_ID=")[^"]+(")'), '$id'),
    (RegExp(r'(ONRAMPER_SDK_SHA256=")[^"]+(")'), sha),
  ]);
  edit('ios/Tests/OnramperSdkPluginTests.swift', [
    (RegExp(r'(XCTAssertEqual\(try plugin\.sdkVersion\(\), ")[\d.]+(")'), core),
  ]);
  setWrapperVersion(wrapper);
  changelogStub(wrapper, core, 'OnramperSDK for iOS $core');

  // Release candidates get no Compatibility matrix row.
  if (!isReleaseCandidate(wrapper)) {
    final readme = File('README.md');
    // The latest row of the same Release line (on release/X.Y the matrix
    // also lists newer lines), else the newest.
    final rows = matrixRows(readme.readAsStringSync());
    final line = parseVersion(wrapper)!.take(2).join('.');
    final previous = rows.firstWhere((row) => row.first.startsWith('$line.'),
        orElse: () => rows.first);
    readme.writeAsStringSync(addMatrixRow(readme.readAsStringSync(), [
      wrapper,
      core,
      iosMinimum(),
      option(args, 'headless-api') ?? previous[3],
      stripe,
    ]));
  }

  stdout.writeln('Wrapper $wrapper now embeds Core SDK $core (commit $commit, '
      'asset $id). Check the README Compatibility matrix row, fill in the '
      'CHANGELOG.md stub, then run flutter test.');
}

Future<String> _get(String url, {bool json = true}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    if (json) request.headers.set('Accept', 'application/vnd.github+json');
    final token = Platform.environment['GITHUB_TOKEN'];
    if (token != null && token.isNotEmpty) {
      request.headers.set('Authorization', 'Bearer $token');
    }
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw StateError('GET $url: HTTP ${response.statusCode}');
    }
    return body;
  } finally {
    client.close();
  }
}

Future<Map<String, dynamic>> _github(String path) async =>
    jsonDecode(await _get('$_repo$path')) as Map<String, dynamic>;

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

/// The exact Stripe iOS SDK version onramper-ios pins at [commit], or `—`.
Future<String> _stripePin(String commit) async {
  final manifest = await _get(
      'https://raw.githubusercontent.com/onramper/onramper-ios/$commit/Package.swift',
      json: false);
  return RegExp(r'stripe-ios-spm", exact: "([^"]+)"')
          .firstMatch(manifest)?[1] ??
      '—';
}
