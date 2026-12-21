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
