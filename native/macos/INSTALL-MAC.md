# Install or update Mātrā 1.9.1 for Mac

Build **1910**. The universal DMG contains Apple Silicon and Intel code and
requires macOS 15 or later. Native glass needs macOS 26; earlier systems use
the solid fallback.

## First installation or recovery from a build below 1904

1. Download `Matra-1.9.1-macOS-universal.dmg` and `SHA256SUMS.txt` from the
   [1.9.1 release](https://github.com/panditfloki/matra/releases/tag/v1.9.1).
2. Verify the DMG against the checksum, then quit Mātrā from its menu or Settings.
3. Open the DMG and drag Matra.app onto Applications. Choose Replace if an older
   copy exists.
4. Eject the disk image. Launch Mātrā from Applications, not from the disk image.

```sh
shasum -a 256 ~/Downloads/Matra-1.9.1-macOS-universal.dmg
```

Existing preferences, usage data and provider sign-ins are retained. Existing
provider permissions may need confirmation after replacing a local build.

**Builds below 1904 need this manual replacement once.** Their installed updater
cannot complete the recovery. The feed gives them an informational update; use
**Settings → View releases on GitHub** or the direct release link above. Repeatedly
trying the old updater does not repair it.

## Updates from build 1904 onward

Choose **Check for updates** in the regular Mātrā app. The separate Development
app has its own settings and does not receive these updates.

## Live usage

Enable **Grok Build** in Settings → AI Sources after signing in with Grok CLI 2.x.
For a shared plan, the weekly figure already includes Grok and Grok Bot.
Enable **Antigravity** for the default signed-in CLI profile. Choose **Display →
Show remaining instead of used** to see how much is left.

## Signing

This build is ad-hoc signed and has no Apple notarization. If macOS blocks
the app, review the warning with protections enabled. Verify the checksum
against the release and get updates through the signed feed.

© 2026 dydxfx · https://dydxfx.com
