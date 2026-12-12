# CatBoard

[Roadmap and release checklist](TODO.md)

A macOS 26 menu bar utility for Apple silicon MacBooks. This is a hardware-test build. It always starts unlocked. It is intended for accidental input during playback, not access control.

## Install from source

Use a Mac account that can write to Applications, with a login keychain and the Xcode command line tools installed. Run `xcode-select --install` if needed. Review the source and scripts before running them. CatBoard uses a privileged helper to block built-in input. Run these commands as your login user, without sudo.

```sh
git clone https://github.com/0xM619/CatBoard.git
cd CatBoard
./install.sh
```

The first run creates **CatBoard Local Signing** on your Mac, builds the app and verifies it before copying it to **/Applications/CatBoard.app**. If Keychain asks about **codesign** using this key, choose **Allow** for your build. No Developer Program membership, global certificate trust change or shared signing key is needed. The installer does not grant input permissions.

1. Open CatBoard from Applications. Choose **Enable helper** and approve the background item if prompted.
2. Allow Input Monitoring for this copy. Accessibility is needed only for all-pointer filtering.
3. Choose **Recheck access**, run the 10-second test and verify input returns. Check your external devices and gestures before enabling longer locks.

### Upgrade from source

Use the same Mac login, keychain and installation path. In the existing app, unlock and choose **Settings → Remove helper and quit** before replacement. This retires the old helper because the app and helper check each other's exact executable hash. Helper approval may be required again. In the checkout, run `git pull --ff-only`, review the changes, then run `./install.sh` again. Reopen the installed copy and repeat setup checks. Report any unexpected privacy prompts. Matching signatures alone cannot prove that macOS retained permissions.

**Migrating from the development link** in this checkout is a one-time exception. Run `./install.sh --prepare` to build without replacing the app. After **Remove helper and quit**, run `./install.sh --migrate` to replace the recognized development link with a verified app and trash the old development copy. Expect fresh preferences and privacy prompts because the bundle ID changes. Other links, unsigned copies and different signing identities are rejected. For a normal prepared local package, use `./install.sh --prepared`.

### Signing and sharing the source

Each user generates their own ten-year code-signing certificate. The setup script creates temporary key material in a private directory, imports the private key as non-exportable into the login Keychain, then deletes the temporary files. It pins the public certificate fingerprint at `~/Library/Application Support/CatBoard/local-signing.sha1`. The SHA-1 fingerprint identifies the certificate for codesign. The certificate is signed using SHA-256. The app's designated requirement binds its bundle ID to that exact certificate. A self-signed certificate can show as untrusted. Leave system trust settings alone.

Keep the key and fingerprint across builds. If the fingerprint file is lost, verify the original **CatBoard Local Signing** certificate against `codesign -d -r- /Applications/CatBoard.app` and `security find-identity -p codesigning`. Only restore the matching 40-character uppercase fingerprint. A missing key, new Mac or expired certificate needs a planned migration and potentially new approvals. Never publish private keys, keychains or locally signed app bundles. Share the source and these instructions. Use the separate Developer ID process below for downloadable binaries.

To test locally, run `./install.sh --prepare` and `./Tools/test-install.sh`. The test uses a temporary Applications directory, skips the live process check and signs a second build. It does not launch the app, operate devices or test macOS permissions.

## CatBoard 0.6.0

Setup checks the signed helper’s build, protocol revision, installation path and active session before enabling protection. A lost or timed-out connection gets one automatic retry. Expand **Access details and recovery** to see the running copy and permission status. Recheck access before using **Repair helper**. Repair is manual and can require administrator approval.

Sleep, screen lock and user switching cancel locks and countdowns. On wake, CatBoard checks the helper again and stays unlocked. A gap of two seconds or more in the controller or capture loop also cancels protection. To replace a local build, use **Settings → Remove helper and quit** first.

### Appearance

The orange tabby is awake when input is available and asleep while a lock is active. The main button shows the current action and shortcut. A lock displays the time left, the affected devices and the emergency unlock reminder. The gear opens Setup and Settings.

Choose 30 minutes, 1 hour, 2 hours or 3 hours directly in the popover. Select **Other** to type a duration from 1 to 1,440 minutes or use the stepper. macOS Reduce Motion pauses the illustration and countdown transitions. The confirmation overlay stays silent unless sound is enabled.

## Protection presets

| Preset | Blocked devices | Auto-unlock | Delay |
| --- | --- | --- | --- |
| Cat Mode | Built-in keyboard and trackpad | 2 hours | Off |
| Movie Night | Built-in keyboard and trackpad | 3 hours | 5 seconds |
| Cleaning | Built-in keyboard and trackpad | 5 minutes | Off |
| Reading | Built-in keyboard only | 1 hour | Off |
| Custom | Your last manual selection | 1–1,440 minutes | Optional |

Choose a preset in the menu bar. Editing the device selection, duration or delay saves Custom. Use Setup to choose devices and test each mode. In Reading, trackpad input and gestures should work. Tests always start without a delay and cannot be extended.

Press the lock shortcut again or click Cancel lock during the five-second countdown to cancel. While locked, use **Control + Option + Command + E** or the menu bar to add 30 minutes, up to 24 hours total. Change the shortcut under Settings. The optional silent one-minute warning is off by default. It resets after an extension.

## First use

1. Launch /Applications/CatBoard.app. Look for the cat outline in the menu bar. If the settings window is closed, click the cat and choose Settings.
2. On the Setup tab, choose **Enable helper**. Approve CatBoard in General → Login Items & Extensions and grant Input Monitoring under Privacy & Security. Setup checks for changes while you work. If approval stalls, expand **Access details and recovery** for recovery instructions and the location of this copy. To uninstall, first choose **Remove helper** on the Settings tab.
3. Start the **10-second test** with the built-in option. When the countdown appears, try typing a letter, clicking, scrolling and swiping over the test window. Check any external devices separately. The window shows whether keyboard or pointer activity reached it, including external events. It does not save typed characters or identify the source. Press **Control + Option + Command + K** on the built-in keyboard before time runs out. Review the results and confirm built-in blocking, external device behavior and gestures before enabling longer locks. Closing the window stops the test. Retesting disables longer locks until verification succeeds again.
4. If the built-in trackpad cannot be captured, explicitly choose the all-pointing-devices option. Grant **Accessibility** and repeat the test. In this mode all mice and trackpads lose ordinary movement, clicks, drags and scrolling. Test from a safe window. Multi-finger system gestures can escape this filter.
5. After confirmation, lock or unlock from the menu bar or press the toggle shortcut. Release the keys to finish arming. Settings supports alternate combinations using physical US letter or digit positions and at least two modifiers. The default timeout is two hours. Change the timeout before locking. Verification is remembered separately for each mode, unlock shortcut and OS build. Changing the unlock shortcut or OS build requires a new test.

## Recovery

- If the helper is approved but unreachable after moving or replacing CatBoard, open the installed copy in Applications. Choose **Setup → Recheck access → Repair helper**. This replaces only the CatBoard helper registration and may require fresh admin approval. In 0.3.0 use **Settings → Remove helper**, then **Setup → Enable helper**. Leave Input Monitoring and Accessibility alone during this repair.

- Hold Control + Option + Command + Escape together for five seconds. Either keyboard can also send the normal unlock shortcut. With separate shortcuts, use the assigned unlock combination.
- In built-in mode use an external mouse to choose Unlock or Quit. If necessary, use an external keyboard to force quit CatBoard via Activity Monitor. The worker exits on parent pipe closure and has a three-second alarm refreshed by heartbeats. If the UI is stalled, allow an additional heartbeat interval. Every lock has a time limit.
- If capture fails with 0xe00002e2, macOS denied access. Check permissions and relaunch. If the error persists, leave CatBoard unlocked. If the helper cannot start, copy the exact status from Settings. Do not run the menu bar app as root.
- No guarantees for power, Touch ID, brightness, media controls, secure input, or system gestures. A successful device open alone does not prove suppression. Hardware recognition intentionally requires a unique Apple built-in FIFO keyboard and, for selective mode, a separate built-in trackpad.

## Development

Open Package.swift in Xcode or use the Swift command line tools. Run swift test, then python3 Tools/watchdog.py. The second command compiles a simulation with all device operations disabled. Run `./install.sh --prepare` to set up signing and produce `dist/local/CatBoard.app`. Subsequent `./build.sh --local` builds require the pinned identity and never fall back to ad-hoc signing. Keep experimental builds away from the working installation. Quit the existing copy before replacing it. Run the packaged application for privacy and login-item testing.

The UI registers Carbon shortcuts. A temporary unprivileged worker requests a time-limited lease over XPC from the administrator-approved device service. They use separate processes of the same signed executable, enforcing its code hash in both directions. The service accepts only the foreground user, releases on disconnect or two seconds of missed renewals and arms its own three-second alarm while capturing. Only the device service opens HID devices. It handles HID keyboard usages in memory, retains currently held keys and reports the confirmed expiry, status and any capture error to the UI. No key history, analytics or network services. Pointer filtering uses a session event tap only in the opt-in mode.

## Physical acceptance checklist

After a successful safety test verify the external shortcut, both emergency holds, media keys, scrolling and desktop gestures, sleep, session change, permission revocation, force quit and recovery after relaunch. Check for stuck modifiers over 100 physical cycles. Play full-screen video for two hours and verify the timer, focus and playback. Measure idle CPU in Activity Monitor (goal below 1%). Simulations do not count as hardware acceptance.

### Replacing isolated development builds

The development packaging script verifies the new signature before moving superseded development packages to Trash. It updates the Applications link when it points to a retired package. A running CatBoard or registered helper blocks replacement. Remove the helper in Settings and quit before switching. Keep the active build at the same path after granting permissions. Release archives kept outside the build output are independent of this cleanup.

### Isolated development builds

Use `./build.sh --development` to stage a test build in `dist/development-0.6` with separate app and service identifiers. It uses its own preferences and requires independent macOS approvals. Quit the previous version and remove its helper from CatBoard Settings before switching. The 0.6 development build has separate identifiers. Keep the bundle in its final location before enabling the helper. The Applications link points to this working copy. Avoid running both builds at once because they register the same shortcuts. Never distribute this variant as an update.

## Developer ID binary distribution

- Run `security find-identity -v -p codesigning` to find a local Developer ID Application identity with its private key. Keep the key in Keychain. Release packaging requests a secure timestamp and leaves the running development app and Applications link alone.
- Set `CATBOARD_SIGN_IDENTITY` to the Developer ID Application identity for the same Apple team across releases. Keep the bundle ID, installation path and service label stable. Use `./build.sh --first-release` only for the first Developer ID distribution. Existing ad-hoc testers may need to approve the app again during that migration.
- Move each actual release out of `dist/release` into an archive. Increment the integer `CFBundleVersion` for every update. For subsequent builds use `./build.sh --update /path/to/previous/CatBoard.app`. This checks both Developer ID signatures, matching team, bundle and helper identities, increasing build number and both designated requirements before placing the bundle in `dist/release`. Notarize and staple before distribution. No automatic updater is installed.
- The helper checks the exact executable hash on each side of XPC. Keep that check. An updater must end active locks, quit the old app, and ensure the previous helper process has exited before starting the replacement. Preserve the service registration. Do not routinely unregister or reset user consent.
- Before shipping, test a real upgrade on a second Mac with the previous helper running. Confirm Input Monitoring, optional Accessibility, helper approval, and launch-at-login persist. Run the 10-second test in all three modes and repeat after reboot. Treat unexpected prompts or stale helper connections as release blockers. Signature checks alone cannot verify these behaviors.
