import 'package:flutter_test/flutter_test.dart';

import '../tool/versions.dart';

const _readme = '''
Intro.

<!-- compatibility-matrix:start -->
| Wrapper version | Core SDK version | iOS minimum | Headless API | Stripe iOS SDK |
| -- | -- | -- | -- | -- |
| 1.6.1 | 1.6.1 | 16.0 | v1, v2 (Stripe) | 26.15.1 |
| 1.3.1 | 1.3.1 | 16.0 | v1 | — |
<!-- compatibility-matrix:end -->

Outro.
''';

void main() {
  group('versionPairError', () {
    for (final (wrapper, core) in [
      ('1.6.1', '1.6.1'),
      ('1.6.2', '1.6.1'),
      ('1.6.3', '1.6.2'),
      ('1.7.0-rc.1', '1.7.0-rc.1'),
      ('1.7.0-rc.2', '1.7.0'),
    ]) {
      test('Wrapper $wrapper may embed Core SDK $core', () {
        expect(versionPairError(wrapper, core), isNull);
      });
    }
    for (final (wrapper, core) in [
      ('1.7.0', '1.6.1'),
      ('2.6.1', '1.6.1'),
      ('1.6.0', '1.6.1'),
      ('1.6.1+1', '1.6.1'),
      ('1.7.0', '1.7.0-rc.1'),
      ('1.7.0-beta.1', '1.7.0'),
    ]) {
      test('Wrapper $wrapper may not embed Core SDK $core', () {
        expect(versionPairError(wrapper, core), isNotNull);
      });
    }
  });

  group('nextWrapperForCore', () {
    test('a new Release line starts at the Core SDK version', () {
      expect(nextWrapperForCore('1.6.2', '1.7.0'), '1.7.0');
    });
    test('a Core SDK fix after a Wrapper-only fix takes the next patch', () {
      expect(nextWrapperForCore('1.6.2', '1.6.2'), '1.6.3');
    });
    test('a Release candidate Core SDK defaults to the same version', () {
      expect(nextWrapperForCore('1.6.2', '1.7.0-rc.1'), '1.7.0-rc.1');
    });
    test('the release after a Release candidate is its X.Y.Z', () {
      expect(nextWrapperForCore('1.7.0-rc.2', '1.7.0'), '1.7.0');
    });
    test('a Core SDK fix takes its own patch when it is higher', () {
      expect(nextWrapperForCore('1.6.1', '1.6.4'), '1.6.4');
      expect(nextWrapperForCore('1.6.1', '1.6.2'), '1.6.2');
    });
  });

  test('nextWrapperPatch', () {
    expect(nextWrapperPatch('1.6.1'), '1.6.2');
    expect(() => nextWrapperPatch('1.7.0-rc.1'), throwsArgumentError);
  });

  test('isReleaseCandidate', () {
    expect(isReleaseCandidate('1.7.0-rc.1'), isTrue);
    expect(isReleaseCandidate('1.7.0'), isFalse);
  });

  test('matrixRows reads the table, newest first', () {
    expect(matrixRows(_readme), [
      ['1.6.1', '1.6.1', '16.0', 'v1, v2 (Stripe)', '26.15.1'],
      ['1.3.1', '1.3.1', '16.0', 'v1', '—'],
    ]);
  });

  test('addMatrixRow puts the release first', () {
    final readme = addMatrixRow(
        _readme, ['1.6.2', '1.6.1', '16.0', 'v1, v2 (Stripe)', '26.15.1']);
    expect(matrixRows(readme).map((row) => row.first),
        ['1.6.2', '1.6.1', '1.3.1']);
    expect(readme, startsWith('Intro.\n'));
    expect(readme, endsWith('Outro.\n'));
  });

  test('addMatrixRow keeps a Backport below newer lines', () {
    final readme = addMatrixRow(_readme, ['1.3.2', '1.3.1', '16.0', 'v1', '—']);
    expect(matrixRows(readme).map((row) => row.first),
        ['1.6.1', '1.3.2', '1.3.1']);
  });

  test('addMatrixRow replaces a row for the same version', () {
    final readme =
        addMatrixRow(_readme, ['1.6.1', '1.6.1', '16.0', 'v1', '26.15.1']);
    expect(matrixRows(readme), [
      ['1.6.1', '1.6.1', '16.0', 'v1', '26.15.1'],
      ['1.3.1', '1.3.1', '16.0', 'v1', '—'],
    ]);
  });

  test('a README without the matrix is an error', () {
    expect(() => matrixRows('No table.'), throwsStateError);
  });
}
