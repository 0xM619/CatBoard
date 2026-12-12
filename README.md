# CatBoard

[Roadmap and release checklist](TODO.md)

A personal macOS 26 menu bar utility for this Apple silicon MacBook. This is a hardware-test build. It always starts unlocked. It is intended for accidental input during playback, not access control.

## First use

1. Launch /Applications/CatBoard.app. Look for the cat outline in the menu bar. If the settings window is closed, click the cat and choose Settings.
2. In Input protection, choose **Enable helper**. Approve CatBoard in General → Login Items & Extensions if prompted, then return to CatBoard. The helper runs as a system daemon on demand to take exclusive control of the built-in devices. The earlier build failed with 0xe00002c1 (insufficient privilege). To unregister the daemon, click **Remove** beside Device helper before uninstalling the app. For Input Monitoring, click Allow and grant **Input Monitoring** to CatBoard in macOS Privacy & Security. If the entry is missing, use the plus button to add the installed app. Quit CatBoard from the menu bar and reopen it if requested. An ad-hoc rebuild can require removing and re-adding the entry.
3. Start with the built-in option. Connect an external keyboard and mouse. Save your work and open an empty text document. Start the 10-second test. Try a letter on the built-in keyboard, move and click the trackpad, then check that external typing and pointing still work. Use **Control + Option + Command + K** on the built-in keyboard before the timer expires. Repeat the test as needed. Only that keyboard's unlock recognition enables manual confirmation in Settings. Confirm only if the selected inputs stopped and external devices worked as expected.
4. If the built-in trackpad cannot be captured, explicitly choose the all-pointing-devices option. Grant **Accessibility** and repeat the test. In this mode all mice and trackpads lose ordinary movement, clicks, drags and scrolling. Test from a safe window. Multi-finger system gestures can escape this filter.
5. After confirmation, lock or unlock from the menu bar or press the toggle shortcut. Release the keys to finish arming. Settings supports alternate combinations using physical US letter or digit positions and at least two modifiers. The default timeout is two hours. Change the timeout before locking. Changing the unlock combination, mode or OS build requires verification again.

## Recovery

- Hold Control + Option + Command + Escape together for five seconds. Either keyboard can also send the normal unlock shortcut. With separate shortcuts, use the assigned unlock combination.
- In built-in mode use an external mouse to choose Unlock or Quit. If necessary, use an external keyboard to force quit CatBoard via Activity Monitor. The worker exits on parent pipe closure and has a three-second alarm refreshed by heartbeats. If the UI is stalled, allow an additional heartbeat interval. Every lock has a time limit.
- If capture fails with 0xe00002e2, macOS denied access. Check permissions and relaunch. If the error persists, leave CatBoard unlocked. If the helper cannot start, copy the exact status from Settings. Do not run the menu bar app as root.
- No guarantees for power, Touch ID, brightness, media controls, secure input, or system gestures. A successful device open alone does not prove suppression. Hardware recognition intentionally requires a unique Apple built-in FIFO keyboard and, for selective mode, a separate built-in trackpad.

## Development

Open Package.swift in Xcode or use the Swift command line tools. Run swift test, then python3 Tools/watchdog.py. The second command compiles a simulation with all device operations disabled. Run `./build.sh --local` to produce `dist/local/CatBoard.app`. This defaults to ad-hoc signing. Keep experimental builds away from the working installation. Quit the existing copy before replacing it. Run the packaged application for privacy and login-item testing.

The UI registers Carbon shortcuts. A temporary unprivileged worker requests a time-limited lease over XPC from the administrator-approved device service. They use separate processes of the same signed executable, enforcing its code hash in both directions. The service accepts only the foreground user, releases on disconnect or two seconds of missed renewals and arms its own three-second alarm while capturing. Only the device service opens HID devices. It handles HID keyboard usages in memory, retains currently held keys and sends only a ready byte and exit status to the UI. No key history, analytics or network services. Pointer filtering uses a session event tap only in the opt-in mode.

## Physical acceptance checklist

After a successful safety test verify the external shortcut, both emergency holds, media keys, scrolling and desktop gestures, sleep, session change, permission revocation, force quit and recovery after relaunch. Check for stuck modifiers over 100 physical cycles. Play full-screen video for two hours and verify the timer, focus and playback. Measure idle CPU in Activity Monitor (goal below 1%). Simulations do not count as hardware acceptance.

## Release continuity

- Set `CATBOARD_SIGN_IDENTITY` to the Developer ID Application identity for the same Apple team across releases. Keep the bundle ID, installation path and service label stable. Use `./build.sh --first-release` only for the first Developer ID distribution. Existing ad-hoc testers may need to approve the app again during that migration.
- Archive each actual release. For subsequent builds use `./build.sh --update /path/to/previous/CatBoard.app`. This checks the candidate's Developer ID signature and both designated requirements before placing the bundle in `dist/release`. Notarize and staple before distribution. No automatic updater is installed.
- The helper checks the exact executable hash on each side of XPC. Keep that check. An updater must end active locks, quit the old app, and ensure the previous helper process has exited before starting the replacement. Preserve the service registration. Do not routinely unregister or reset user consent.
- Before shipping, test a real upgrade on a second Mac with the previous helper running. Confirm Input Monitoring, optional Accessibility, helper approval, and launch-at-login persist. Run the 10-second test in both modes and repeat after reboot. Treat unexpected prompts or stale helper connections as release blockers. Signature checks alone cannot verify these behaviors.
