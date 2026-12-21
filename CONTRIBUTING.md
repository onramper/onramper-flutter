# Contributing

For maintainers of `onramper_flutter`. The terms (Core SDK, Wrapper version,
Release line, Public API snapshot, Backport, Release candidate, Compatibility
matrix) are those of the OnramperSDK glossary.

## Public API snapshot

`api/onramper_flutter.api.json` records the package's public Dart API, as
[dart_apitool](https://pub.dev/packages/dart_apitool) extracts it. The snapshot
at a release tag is that version's API. Nobody edits it by hand.

After changing anything under `lib/` that a partner can reach, regenerate it
and commit the result:

```bash
dart pub global activate dart_apitool 0.23.2
dart run tool/api_snapshot.dart
```

The `api` workflow checks two things:

- **snapshot**: the committed snapshot matches the code. A stale one fails
  (`dart run tool/api_snapshot.dart --check` runs the same check locally).
- **breaking-changes** (pull requests): `dart_apitool diff` compares the
  package with the highest stable pub.dev release at or below its version:
  the same version while it is unreleased, the previous release of the line
  for a patch or a Backport, the previous line's last release for a new minor
  or a Release candidate. Additions pass. A breaking change, such as a removed
  member or a new required parameter, fails unless the version is a major bump
  or the pull request carries the `sdk-api-break-approved` label. Adding or
  removing the label re-runs the check.

Only Egor, Panos or Shayne (the snapshot's code owners) add
`sdk-api-break-approved`, after agreeing the break is intended and the
CHANGELOG says what partners have to change. Deprecate an API in a minor
(`@Deprecated`, plus a CHANGELOG "Deprecated" entry) and remove it only in the
next major.

A new enum value, such as a new `OnramperErrorKind`, is allowed in a minor
and dart_apitool reports it as non-breaking, although a partner's exhaustive
`switch` stops compiling. List new values in the CHANGELOG.

The Pigeon DTOs in `lib/src/platform/pigeon.g.dart` are not exported, but
dart_apitool counts them because public members reach them (`fromDto`,
`toDto`, `OnramperClient.forTesting`, and `OnramperClient` implementing
`OnramperFlutterApi`). A new non-nullable field in a Pigeon class is therefore
reported as breaking. When the change is internal to the bridge, say so in the
pull request so an approver can add the label.

The plugin's Swift code is not part of this API: the Core SDK's own gate in
sdk-ios covers the iOS side.

## Versions

The Wrapper version (this package's version) keeps the embedded Core SDK's
major.minor and numbers its own patch:

| Event | Core SDK | onramper_flutter |
| --- | --- | --- |
| Core feature release | 1.6.0 | 1.6.0 |
| Core fix | 1.6.1 | 1.6.1 |
| Wrapper-only fix | 1.6.1 | 1.6.2, embedding Core 1.6.1 |
| Next Core fix | 1.6.2 | 1.6.3, embedding Core 1.6.2 |

The old `X.Y.Z+N` scheme and the four-part podspec version are gone: the
podspec's `s.version` is the Wrapper version. The Core SDK is declared on its
own, in `ios/onramper_flutter.podspec` (`ONRAMPER_SDK_VERSION`, and the
release asset's `ONRAMPER_SDK_ASSET_ID` and `ONRAMPER_SDK_SHA256`) and in
`ios/onramper_flutter/Package.swift` (the commit of that release's tag).

Prepare a release in a pull request with one of:

```bash
# Embed a new Core SDK release. The Wrapper version defaults to the Core
# SDK's on a new Release line, otherwise to the next patch.
dart run tool/bump_ios.dart 1.6.2 [--wrapper 1.6.3] [--headless-api "v1, v2 (Stripe)"]

# A fix in this plugin alone, on the Core SDK it already embeds.
dart run tool/bump_wrapper.dart [1.6.2]
```

Both set the version in `pubspec.yaml`, the podspec,
`OnramperClient.wrapperVersion`, the example app and the install snippets, add
a CHANGELOG stub whose first line names the Core SDK (`Bundles
[OnramperSDK](https://github.com/onramper/onramper-ios) **vX.Y.Z**`), and add
the README Compatibility matrix row. Check the row's Headless API cell: it is
copied from the previous row unless you pass `--headless-api`.

The `release` workflow (Actions → release → Run workflow, version `X.Y.Z`)
then refuses the release unless pubspec and podspec carry that version, the
podspec's Core SDK has the same major.minor and a patch no higher than the
Wrapper's, the Swift
package pins that Core SDK's tag, the CHANGELOG entry names it, and the README
Compatibility matrix has the row. It tags the verified commit and starts
`publish`, which waits for approval on the `pub.dev` environment.

The iOS SDK compares a Wrapper's version with its own by major.minor, so hold
the first Wrapper-only release until the Core SDK and headless-service that do
so have shipped; until then a Wrapper-only release is reported as a version
mismatch.
