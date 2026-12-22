# StayUp

Keep your MacBook awake with the lid closed. Set a timer from the menu bar, pause on battery power and let normal sleep resume when the timer ends.

**[Download StayUp.dmg](https://github.com/DrakeDon/StayUp/releases/latest/download/StayUp.dmg)** · [Release notes and checksum](https://github.com/DrakeDon/StayUp/releases/latest) · macOS 13 or later · Intel and Apple silicon

## Install

1. Open the disk image and double-click **StayUp.pkg**.
2. Approve installation of the app and its system helper. The helper needs administrator access to change sleep settings for the entire Mac.
3. Launch StayUp from Applications. Allow the background item if prompted. Click the moon in the menu bar, choose a timer and switch on **Keep awake**.

The installer is unsigned. The app and helper use ad hoc signatures. Apple has not notarized this download. If macOS blocks installation, review [Apple’s guidance](https://support.apple.com/102445) and proceed only if you trust the source.

To upgrade, end any active session, quit and rerun the installer. To uninstall, stop the session, disable launch at login, quit, run **Remove-StayUp-Helper.pkg**, then move StayUp.app to the Trash. Keep the removal package for this purpose. Install only one menu bar edition at a time.

<img src="docs/panel.png" alt="StayUp showing an active session with 47 minutes left" width="338">

* Choose a timer from 15 minutes to four hours, or leave it at **Never**. Changing the timer restarts the countdown. Editing a safety setting keeps the existing deadline.
* Pause on battery with **Only on external power**, or choose a battery cutoff from 5% to 50% (default 20%). Missing battery data on battery power pauses the session.
* **Pause when hot** responds to serious thermal pressure. Critical pressure always pauses the session. A paused session allows normal sleep and can resume when conditions improve, provided the session and heartbeat are still valid.
* Use the gear menu for launch at login, About, helper management, updates on configured builds, and Quit.

**Keep air vents clear.** Don’t carry a running laptop in a closed bag. Heat protection can’t guarantee safe operation in an enclosed space.

## Just one session

Download the StayUp-Terminal artifact from a successful [macOS build](https://github.com/DrakeDon/StayUp/actions/workflows/macos.yml) while signed in to GitHub and unzip the outer archive.

1. Extract **StayUp-Terminal.zip** and double-click **StayUp.command**. No installation is needed.
2. Press Return for one hour, enter a listed number of minutes, or choose 0 to run until stopped. Enter your Mac administrator password at the standard sudo prompt. Terminal hides the characters as you type.
3. Keep the Terminal window open. Press **Control-C** to finish early. Closing the window also signals the worker to restore sleep.

You can also run `./StayUp.command 30 --ac-only` for 30 minutes on external power or `./StayUp.command --check` for a read-only power check. A session pauses on serious thermal pressure and at or below 20% battery while unplugged. The worker monitors the Terminal client with a 90-second heartbeat. It exits after the session. No permanent service is installed. If the worker itself is force-killed or the Mac loses power, check the recovery instructions below.

## Optional developer build with an Apple signing identity

Use Xcode 15 or newer with the macOS SDK, an Apple Development or Developer ID Application signing identity, and access to this repository. In Xcode you can create a development certificate under Settings → Accounts → Manage Certificates.

```sh
git clone https://github.com/DrakeDon/StayUp.git
cd StayUp
scripts/local.sh
```

If several certificates are available, the script lists the names. Run it again with `SIGN_IDENTITY="the full certificate name" scripts/local.sh`. Your keys stay in your login keychain. The build downloads Sparkle, verifies its pinned SHA-256 checksum, and signs the helper and app with the same team.

1. Move `dist/StayUp.app` into **Applications** before opening it. Leave it there while the helper is registered.
2. Click the moon in the menu bar, select **Enable helper**, and approve the background item in System Settings → General → Login Items. macOS may request administrator approval.
3. Choose a timer and switch on **Keep awake**. The icon changes to a sun while awake or a pause symbol when a guard applies. Subsequent toggles use the approved helper.
4. Before removing the app, stop the session, turn off launch at login, choose **Remove helper**, then quit.

The separate **StayUp-preview** artifact and plain `scripts/build.sh` show the interface with system controls disabled. The Terminal and Installer downloads have working power controls built in. Update feeds are optional and only configured for developer releases.

## How sleep is restored

The menu bar edition uses a root launch daemon. The package installs it in /Library/PrivilegedHelperTools with a launchd job and a root-owned list of the two builds’ code hashes. XPC checks the exact app and helper identities for both architectures. The developer build uses `SMAppService` and checks the signing team and bundle identifiers instead. The active console user can start one session. Only the connection that started it may renew, change, or stop it. The helper accepts a small, typed set of requests. It never accepts executable paths or command arguments from the app.

The daemon runs the fixed command `/usr/bin/pmset -a disablesleep 1` and verifies the setting. This affects the **entire Mac**. StayUp refuses to claim an existing override. Avoid using other sleep managers at the same time. The daemon checks safety and expiry once a second during a session. A lost connection releases the override. A frozen client loses its session after 90 seconds without a heartbeat.

Because the setting can persist, the helper writes a recovery marker under `/var/db` before changing it. A restarted menu bar helper retries restoration until it verifies success. Terminal sessions check for a previous Terminal recovery marker on the next run. Both editions share a lock to prevent overlapping writes. If you disable or remove the helper during a session, macOS may prevent recovery. If sleep stays disabled, quit StayUp, check `pmset -g`, and, only if no other tool needs the override, restore normal sleep with `sudo pmset -a disablesleep 0`.

## Build the installer

On macOS with Xcode 15 or newer, run these commands from the repository root. No Apple developer certificate is needed.

```sh
swift test
scripts/verify-service.sh
scripts/installer.sh
scripts/dmg.sh
```

The disk image and its SHA-256 checksum appear in `dist/`.

## Development

* `scripts/command.sh` builds and smoke-tests the Terminal program. `scripts/installer.sh` builds and inspects the installer and removal package on macOS.

* `swift test` runs the portable session, safety and recovery tests. They use simulated writes.
* `scripts/verify-service.sh` checks the XPC interface, signature requirements, property lists and read-only power data on a Mac.
* [macOS CI](https://github.com/DrakeDon/StayUp/actions/workflows/macos.yml) builds for Intel and Apple silicon, checks the bundle signature, and captures three UI states using simulated readings.
* [Validation and distribution](docs/Release.md) covers hardware checks and optional Sparkle updates.

## License

[GNU General Public License v3.0](LICENSE)
