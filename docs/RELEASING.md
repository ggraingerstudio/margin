# Releasing Margin

Margin ships two ways from one target (GGS-234):

| Flavor | Configuration | Sandbox | Updates | Where |
| --- | --- | --- | --- | --- |
| App Store | `AppStore` | On | App Store | TestFlight, then the Mac App Store |
| Direct | `Release` | Off | Sparkle (GGS-128) | GitHub Releases and Homebrew (GGS-99) |

## Free test build (no Apple account)

Until the Apple Developer Program is paid for, `make tester-zip` builds the direct flavor for
Release, signs it ad hoc and zips it to `build/tester/Margin-<version>-<build>-tester.zip`
with `READ ME FIRST.md` (docs/TESTERS.md) beside it. It isn't notarized, so testers open it
once with right-click → Open, or System Settings → Privacy & Security → Open Anyway. Share the
zip directly or as a GitHub pre-release; there's no auto-update, so send a new zip per build.
TestFlight itself needs the paid membership.

The App Store flavor differs only in its entitlements (`Config/Margin-AppStore.entitlements`,
`Config/margin-mcp-AppStore.entitlements`) and the `APPSTORE` compile flag. In it:

- Launch at login starts off, and there's no "Check for updates": App Review Guideline 2.4.5
  wants consent for the first and doesn't allow the second.
- The database lives in the app's container,
  `~/Library/Containers/studio.ggrainger.margin/Data/Library/Application Support/Margin/`.
  A Mac that ran the direct build keeps that data where it was; the two don't share it.
- `margin-mcp` runs in its own sandbox and can't read Margin's settings, so Connect puts
  `--port` in Claude's setup.

## Check the sandboxed build on this Mac

```sh
make smoke-appstore
```

Builds the App Store flavor signed for this Mac only, launches it, and checks: both programs
sandboxed, the privacy manifest present, the database in the container, the server answering,
and the sandboxed bridge reaching it. Quit Margin first; they share a bundle ID.

## First TestFlight build (one-time setup)

1. **Apple Developer Program** membership (developer.apple.com/programs, $99 a year).
2. **Team ID**: copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and fill it in.
   It's gitignored.
3. **Bundle ID**: in Certificates, Identifiers & Profiles, register `studio.ggrainger.margin`
   and `studio.ggrainger.margin.mcp` (or let Xcode do it on the first archive).
4. **App Store Connect record**: My Apps → + → New App, macOS, bundle ID
   `studio.ggrainger.margin`. It needs the public name (GGS-130); a working name is fine for
   TestFlight and can change before review.
5. **API key**: Users and Access → Integrations → App Store Connect API → generate a key with
   App Manager access. Keep the `.p8` outside the repo.
6. **Certificates**: Xcode → Settings → Accounts → your team → Manage Certificates → + for
   Apple Development, Apple Distribution and Mac Installer Distribution. If
   `security find-identity -v -p codesigning` lists none as valid, install Apple's current
   intermediate (apple.com/certificateauthority → Worldwide Developer Relations G3).
7. **First export without the key**: an App Manager key can't create provisioning profiles,
   so run `scripts/release-appstore.sh --no-upload` once with the `ASC_*` variables unset.
   Xcode then uses your signed-in account to make the profiles. After that the key works.

## Each TestFlight build

```sh
export ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_KEY_PATH=~/keys/AuthKey_….p8
make release-appstore
```

Archives with the `AppStore` configuration, signs with your Apple Distribution certificate
(Xcode makes one if needed), and uploads. The build number is the commit count, so each upload
is higher than the last. `scripts/release-appstore.sh --no-upload` does everything but upload.

Before uploading, `scripts/check-appstore-signing.sh` checks that every bundle and program in
the package is signed with the certificate in its provisioning profile, and stops the release
if one isn't. App Store Connect rejects such a build (error 90284) only after the upload. If
macOS asks whether `codesign` may use your key, choose Always Allow.

Then in App Store Connect → TestFlight: add yourself as an internal tester and install from the
TestFlight app on another Mac. Smoke test there: ⌥Space opens Home, add a to-do, write a note,
connect Claude in Settings → Connections.

## App Store screenshots

```sh
make screenshots
```

Opens a throwaway copy of Margin on made-up data, saves the five screens in the Mac layouts
(Figma, App Store content) to `build/screenshots/`, and quits. It never opens your own to-dos,
notes or settings. Leave the Mac alone for the half minute it takes. Without a Mac, run the
Screenshots workflow on GitHub and download its `screenshots` artifact.

The pictures are of the panel only, with clear corners: put each one in its layout in Figma,
then export the layouts for App Store Connect.

## App Store review notes

- **Privacy**: "Data Not Collected". `PrivacyInfo.xcprivacy` declares no tracking and one
  required-reason API (UserDefaults, CA92.1). Feedback (GGS-233) sends only what the user types.
- **Encryption**: `ITSAppUsesNonExemptEncryption` is false, so no export questions per upload.
- **Local server**: explain in the review notes that Margin listens on 127.0.0.1 only, for AI
  apps the user connects in Settings, each with its own token.
- **Privacy policy**: Settings → About links to https://marginapp.studio/privacy. That page has
  to be live before you submit.
- **Version**: `MARKETING_VERSION` in `project.yml` has to match the version in App Store
  Connect. Raise both for each release.
- **Open-source licenses**: Settings → About opens `App/Resources/Acknowledgements.txt`. Add to
  it when you add a library or font.
- **iPhone and iPad later**: keep `studio.ggrainger.margin` for the iOS app too, and use Add
  Platform on this same record. Two separate records can't be merged.
