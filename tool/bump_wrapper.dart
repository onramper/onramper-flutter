// Prepares a Wrapper-only release: a fix in this plugin alone, on the Core
// SDK it already embeds.
//
//   dart run tool/bump_wrapper.dart [X.Y.Z | X.Y.Z-rc.N]
//
// Sets the Wrapper version (default: the next patch), adds a CHANGELOG stub
// naming the embedded Core SDK, and, unless it is a Release candidate, adds
// the README Compatibility matrix row, copying the Headless API and Stripe
// cells from the row of the same Core SDK.
// The Core SDK pins don't change; use tool/bump_ios.dart for a new Core SDK.
import 'dart:io';

import 'versions.dart';

void main(List<String> args) {
  if (args.length > 1 || args.any((a) => a.startsWith('-'))) {
    stderr.writeln('usage: dart run tool/bump_wrapper.dart [X.Y.Z[-rc.N]]');
    exit(64);
  }
  final current = wrapperVersion();
  final core = coreVersion();
  if (args.isEmpty && isReleaseCandidate(current)) {
    stderr.writeln('$current is a Release candidate: name the next version.');
    exit(64);
  }
  final wrapper = args.isEmpty ? nextWrapperPatch(current) : args.single;
  final error = versionPairError(wrapper, core);
  if (error != null) {
    stderr.writeln(error);
    exit(64);
  }

  final readme = File('README.md');
  final rc = isReleaseCandidate(wrapper);
  final sameCore = rc
      ? null
      : matrixRows(readme.readAsStringSync()).firstWhere(
          (row) => row[1] == core,
          orElse: () => throw StateError(
              'The README Compatibility matrix has no row for Core SDK $core.'));

  setWrapperVersion(wrapper);
  changelogStub(wrapper, core, 'TODO: title');
  // Release candidates get no Compatibility matrix row.
  if (sameCore != null) {
    readme.writeAsStringSync(addMatrixRow(readme.readAsStringSync(),
        [wrapper, core, iosMinimum(), sameCore[3], sameCore[4]]));
  }

  stdout.writeln('Wrapper $wrapper embeds Core SDK $core. Fill in the '
      'CHANGELOG.md stub, then run flutter test.');
}
