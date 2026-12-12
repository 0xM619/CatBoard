# CatBoard roadmap

## Next milestone · Reliable movie nights

- [ ] Guide users through helper approval, privacy permissions and the safety test. Show which step failed and how to recover.
- [ ] Add a safe test window with a countdown. Report detected keyboard and pointer activity without recording typed characters. Ask users to confirm external devices and system gestures separately.
- [ ] Offer a five-second delay so users can start playback and enter full screen. Allow cancellation before locking.
- [ ] Add an optional quiet warning one minute before expiry and a configurable shortcut to extend by 30 minutes. Keep the worker and helper deadlines synchronized, retain the maximum duration and never extend on ordinary input.
- [ ] Run the [physical acceptance checklist](README.md#physical-acceptance-checklist) in both modes. Record results by Mac model and macOS version.

## Ideas to evaluate

- [ ] One-click presets for movies and short keyboard cleaning sessions.
- [ ] Keyboard-only mode for people who want to control playback with the trackpad.
- [ ] Shortcuts actions for starting a timed lock and checking status.
- [ ] A shortcut recorder with conflict feedback and keyboard layout support.

## Before public release

- [ ] Configure a stable Developer ID Application certificate. Keep the Apple team, bundle ID, service label and install path consistent. Document possible one-time reapproval for ad-hoc testers.
- [ ] Implement a safe update handoff. End locks and stop the old helper before replacement while preserving its registration. Verify the new helper connects.
- [ ] Archive the first signed release. For updates, run the [signing compatibility check](README.md#release-continuity) against the previous shipped build. Notarize and staple each distribution.
- [ ] Test a clean installation and a signed upgrade on a second Mac. Verify existing Input Monitoring, Accessibility, helper and login settings survive the upgrade and reboot without removing or re-adding the app. Block release on unexpected prompts or failed reconnection.
- [ ] Publish supported hardware, privacy, recovery and uninstall instructions.
