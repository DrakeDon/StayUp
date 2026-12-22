# Validation and distribution

## Before relying on closed-lid operation

Run this checklist on a ventilated MacBook with the signed app in Applications. The hosted macOS runner has no laptop lid and does not register a root service.

1. Check `pmset -g` before starting. Stop if another tool already has `SleepDisabled` set to 1. Approve the helper and confirm the panel updates without reopening the app.
2. Start a short timer with the Mac on power. Confirm `SleepDisabled` changes to 1. Run a timestamp log in Terminal, close the lid for a minute, reopen it and check the log for gaps. Avoid external displays for this test.
3. Select **Only on external power**, unplug, and check that the panel pauses and `SleepDisabled` becomes 0. Reconnect while the session is still valid and confirm it resumes. Test the battery guard by setting its cutoff above the current charge. Use the automated tests for thermal pressure.
4. Test manual stop, timer expiry, normal quit, and force-quit separately. After each, confirm normal sleep returns. To test the watchdog with the lid open, suspend the app process in Activity Monitor or with `kill -STOP <app-pid>`. After 95 seconds check the flag, then use `kill -CONT <app-pid>`. A heartbeat alone must not restart the session.
5. Check launch at login starts in standby. Stop the session before unregistering the helper or replacing the app. Verify a newly installed build can reconnect.

## Signed updates

Local builds omit the update feed by default. A release requires a Developer ID Application certificate, Apple notarization credentials, an HTTPS host for the feed and disk images, and a Sparkle EdDSA key. Keep credentials and private keys out of the repository.

1. Run `scripts/build.sh` once to obtain the verified Sparkle tools. Run `.build/sparkle-tools/generate_keys` on the release Mac and save its public key. Keep the private key in Keychain. Reuse the same key for subsequent versions.
2. Store an Apple notarization profile with `xcrun notarytool store-credentials StayUp`.
3. Set the following variables in your shell, replacing example values. Increase the build number for each release.

```sh
export SIGN_IDENTITY="Developer ID Application: Your Name (ABCDEFGHIJ)"
export TEAM_ID="ABCDEFGHIJ"
export NOTARY_PROFILE="StayUp"
export VERSION="0.1.0"
export BUILD_NUMBER="1"
export UPDATE_URL="https://updates.example.org/stayup/appcast.xml"
export UPDATE_PUBLIC_KEY="your Sparkle public key"
scripts/release.sh
```

The script runs tests, builds both architectures, submits the app and DMG to Apple for notarization, staples the tickets and generates an appcast containing the update signature. Review the files in `dist/release-$BUILD_NUMBER/`. Verify the DMG’s signature and the appcast’s download URL, version and key before publishing. Upload the DMG first, then the appcast to the same HTTPS directory. A private GitHub repository alone does not serve a publicly readable feed.

Test a signed upgrade from the previous version on a separate Mac, including helper reconnection. Automatic update checks and **Check for updates** are available when the build includes the feed and public key.
