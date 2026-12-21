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

The Pigeon bridge (`lib/src/platform/pigeon.g.dart`) is not part of this API,
so changing a Pigeon class moves neither the snapshot nor the gate. Keep it
that way: a public member that takes or returns a Pigeon type (`fromDto`,
`toDto`, `OnramperClient.forTesting`, the native callbacks) is marked
`@internal` (from `package:meta`; dart_apitool leaves such members out), and
`OnramperClient` receives the native callbacks through a private
`OnramperFlutterApi` adapter rather than implementing it. If the snapshot
gains a `...Dto` type, a member is missing `@internal`.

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
copied from the line's latest row (or the newest row on a new line) unless you
pass `--headless-api`.

The `release` workflow (Actions → release → Run workflow from `master`,
version `X.Y.Z`, `source_ref` `master`) then refuses the release unless pubspec and podspec carry that version, the
podspec's Core SDK has the same major.minor and a patch no higher than the
Wrapper's, the Swift
package pins that Core SDK's tag, the CHANGELOG entry names it, and the README
Compatibility matrix has the row. It tags the verified commit and starts
`publish`, which waits for approval on the `pub.dev` environment.

The iOS SDK compares a Wrapper's version with its own by major.minor, so hold
the first Wrapper-only release until the Core SDK and headless-service that do
so have shipped; until then a Wrapper-only release is reported as a version
mismatch.

## Release candidates

A Release candidate, `X.Y.Z-rc.N`, is a pub prerelease: pub resolves it only
for a constraint that names it (`onramper_flutter: 1.7.0-rc.1`), and pub.dev
keeps showing the highest stable version. Cut one on demand, for a major, a
risky minor or a partner's early access, to test the published package and
the example app before the stable tag.

```bash
dart run tool/bump_wrapper.dart 1.6.2-rc.1         # on the Core SDK already embedded
dart run tool/bump_ios.dart 1.7.0-rc.1             # on a Core SDK Release candidate
```

A Release candidate gets a CHANGELOG entry naming its Core SDK but no
Compatibility matrix row, and the install snippets in the docs keep the stable
version. A stable Wrapper never embeds a Core SDK Release candidate. Release
it like any version: `release` with version `1.6.2-rc.1`; the GitHub release
is a prerelease and is not marked latest. When the stable version follows,
bump to it (`dart run tool/bump_wrapper.dart 1.6.2`, or `bump_ios.dart` with
the stable Core SDK).

## Backports

The latest Release line gets every fix. An older line gets a Backport only by
exception: a security or payment-blocking bug, for a named partner who can't
upgrade in time, approved by two of Egor, Panos and Shayne on the Linear
ticket. Only lines partners have from pub.dev can get one: today 1.3 and 1.6
(1.1 has no source tag). The `release` workflow refuses a `release/X.Y` line
with no stable `X.Y.x` on pub.dev.

1. Fix on `master` first, then `git cherry-pick -x` the fix into
   `release/X.Y` through a pull request. A bug that exists only in the old
   line is fixed on `release/X.Y` directly, and the pull request says why
   `master` is unaffected.
2. Create `release/X.Y` from the line's latest tag the first time it's
   needed (`git switch -c release/1.3 v1.3.1`), never ahead of time. Its first
   pull request also brings over from `master`:
   - `.github/workflows/publish.yml`: `publish` runs from the tag, and the
     `release` workflow refuses a branch whose copy differs from master's;
   - `.github/workflows/api.yml` and `tool/`, then
     `dart run tool/api_snapshot.dart`, so the API gate (which compares with
     the line's last release) and the bump tools work there;
   - the README Compatibility matrix block, which the release checks.
3. Bump the version on the branch, in the same or a later pull request:
   `dart run tool/bump_wrapper.dart 1.3.2` for a plugin fix, or
   `dart run tool/bump_ios.dart 1.3.2` when the Core SDK has its own Backport
   on that line.
4. Run `release` from `master` with version `1.3.2` and `source_ref`
   `release/1.3`. It verifies and tags the head of `release/1.3`; `publish`
   accepts a tag on `master` or on `release/X.Y` of the version's line.
   pub.dev needs nothing special: its latest stays the highest stable
   version. The GitHub release is not marked latest.
5. Copy the CHANGELOG entry and the Compatibility matrix row back to `master`
   in a pull request. Both stay newest first, so they go below the newer
   lines' entries and rows.
