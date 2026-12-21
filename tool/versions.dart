// Version files shared by tool/bump_ios.dart and tool/bump_wrapper.dart.
//
// Wrapper version: the Core SDK's major.minor with its own patch. Core SDK
// 1.6.1 ships as Wrapper 1.6.1; a Wrapper-only fix on it is 1.6.2; the next
// Core SDK fix, 1.6.2, then ships as Wrapper 1.6.3.
import 'dart:io';

final _semver = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');

/// `[major, minor, patch]` of a stable `X.Y.Z`, or null.
List<int>? parseVersion(String version) {
  final match = _semver.firstMatch(version);
  return match == null
      ? null
      : [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
}

/// Why [wrapper] can't embed Core SDK [core], or null if it can: same
/// major.minor, and a patch no lower than the Core SDK's.
String? versionPairError(String wrapper, String core) {
  final w = parseVersion(wrapper);
  final c = parseVersion(core);
  if (w == null) return 'Wrapper version $wrapper is not X.Y.Z.';
  if (c == null) return 'Core SDK version $core is not X.Y.Z.';
  if (w[0] != c[0] || w[1] != c[1]) {
    return 'Wrapper $wrapper must have Core SDK $core\'s major.minor '
        '(${c[0]}.${c[1]}.x).';
  }
  if (w[2] < c[2]) {
    return 'Wrapper $wrapper is below the Core SDK $core it embeds.';
  }
  return null;
}

/// The Wrapper version that first embeds Core SDK [core] after Wrapper
/// [current]: the Core SDK's version on a new Release line, otherwise the next
/// patch, and never below the Core SDK's.
String nextWrapperForCore(String current, String core) {
  final w = parseVersion(current)!;
  final c = parseVersion(core)!;
  if (w[0] != c[0] || w[1] != c[1]) return core;
  final patch = w[2] + 1 > c[2] ? w[2] + 1 : c[2];
  return '${c[0]}.${c[1]}.$patch';
}

/// The next Wrapper-only patch after [current].
String nextWrapperPatch(String current) {
  final w = parseVersion(current)!;
  return '${w[0]}.${w[1]}.${w[2] + 1}';
}

String wrapperVersion() =>
    _read('pubspec.yaml', RegExp(r'^version:\s*(\S+)', multiLine: true));

/// The Core SDK version the podspec downloads, without the `v`.
String coreVersion() => _read(
    'ios/onramper_flutter.podspec', RegExp(r'ONRAMPER_SDK_VERSION="v([^"]+)"'));

String iosMinimum() => _read('ios/onramper_flutter.podspec',
    RegExp(r"s\.platform\s*=\s*:ios,\s*'([^']+)'"));

String _read(String path, RegExp pattern) {
  final match = pattern.firstMatch(File(path).readAsStringSync());
  if (match == null) throw StateError('$path: no match for ${pattern.pattern}');
  return match[1]!;
}

/// Sets the Wrapper version everywhere it is written: pubspec, podspec,
/// [OnramperClient.wrapperVersion], the example app and the install snippets.
void setWrapperVersion(String version) {
  edit('pubspec.yaml', [
    (RegExp(r'^(version:\s*)\S+()', multiLine: true), version),
  ]);
  edit('ios/onramper_flutter.podspec', [
    (RegExp(r"(s\.version\s*=\s*')[^']+(')"), version),
  ]);
  edit('lib/src/onramper_client.dart', [
    (RegExp(r"(static const String wrapperVersion = ')[^']+(')"), version),
  ]);
  edit('example/pubspec.yaml', [
    (RegExp(r'^(version:\s*)\S+()', multiLine: true), '$version+1'),
    (RegExp(r'^(  onramper_flutter: \^)\S+()', multiLine: true), version),
  ]);
  for (final doc in [
    'README.md',
    'doc/GETTING_STARTED.md',
    'integration-guide-flutter.md',
  ]) {
    edit(doc, [
      (RegExp(r'(onramper_flutter: \^)[\d.]+()'), version),
      (RegExp(r'(ref: v)[\d.]+()'), version),
    ]);
  }
}

/// The CHANGELOG line that names the Core SDK a version embeds. The release
/// workflow requires it in the version's entry.
String bundlesLine(String core) =>
    'Bundles [OnramperSDK](https://github.com/onramper/onramper-ios) **v$core**';

/// Adds a `## version — title` entry naming the Core SDK, unless the
/// CHANGELOG already has one for [version].
void changelogStub(String version, String core, String title) {
  final file = File('CHANGELOG.md');
  final text = file.readAsStringSync();
  if (RegExp('^## ${RegExp.escape(version)}( |\$)', multiLine: true)
      .hasMatch(text)) {
    return;
  }
  final at = text.indexOf('\n## ');
  file.writeAsStringSync('${text.substring(0, at + 1)}'
      '## $version — $title\n\n'
      '${bundlesLine(core)}.\n\n'
      'TODO: describe the changes.\n\n'
      '${text.substring(at + 1)}');
}

const matrixStart = '<!-- compatibility-matrix:start -->';
const matrixEnd = '<!-- compatibility-matrix:end -->';

/// Rows of the README Compatibility matrix, newest first: Wrapper version,
/// Core SDK version, iOS minimum, Headless API, Stripe iOS SDK.
List<List<String>> matrixRows(String readme) {
  final start = readme.indexOf(matrixStart);
  final end = readme.indexOf(matrixEnd);
  if (start < 0 || end < start) {
    throw StateError('README.md has no $matrixStart … $matrixEnd block.');
  }
  return readme
      .substring(start + matrixStart.length, end)
      .split('\n')
      .where((line) => line.startsWith('|'))
      .skip(2) // header and separator
      .map((line) => line
          .split('|')
          .sublist(1, line.split('|').length - 1)
          .map((cell) => cell.trim())
          .toList())
      .toList();
}

/// [readme] with [row] first in the Compatibility matrix, replacing a row for
/// the same Wrapper version.
String addMatrixRow(String readme, List<String> row) {
  final start = readme.indexOf(matrixStart);
  final end = readme.indexOf(matrixEnd);
  if (start < 0 || end < start) {
    throw StateError('README.md has no $matrixStart … $matrixEnd block.');
  }
  final lines = readme.substring(start + matrixStart.length, end).split('\n');
  final header = lines.indexWhere((line) => line.startsWith('|'));
  final kept = [
    for (final line in lines)
      if (!line.startsWith('| ${row.first} |')) line
  ];
  kept.insert(header + 2, '| ${row.join(' | ')} |');
  return '${readme.substring(0, start + matrixStart.length)}'
      '${kept.join('\n')}'
      '${readme.substring(end)}';
}

/// Replaces what sits between each pattern's two groups; fails if a pattern
/// doesn't match, so a moved line can't be skipped silently.
void edit(String path, List<(RegExp, String)> replacements) {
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

/// The value after `--name` in [args], or null.
String? option(List<String> args, String name) {
  final at = args.indexOf('--$name');
  if (at < 0) return null;
  if (at + 1 >= args.length) throw ArgumentError('--$name needs a value');
  return args[at + 1];
}

/// [args] without `--name value` pairs.
List<String> positional(List<String> args) {
  final out = <String>[];
  for (var i = 0; i < args.length; i++) {
    if (args[i].startsWith('--')) {
      i++;
    } else {
      out.add(args[i]);
    }
  }
  return out;
}
