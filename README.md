# Helium Profile Helper

A windowless macOS agent for Helium's left vertical tab strip. With Helium active,
touch the window's left edge, move onto the visible strip and swipe horizontally
with two fingers. Swipes step between regular Helium windows on the current desktop,
including windows of the same profile. Swipe left for the previous window and right
for the next, regardless of the Natural Scrolling setting. The first eligible window
of Helium's Default profile stays leftmost. Other windows follow opening order,
newest on the right. Moving or focusing a window does not reorder it. For windows
already open when the helper starts, it estimates opening order from back to front.
Swiping outward
at either end does nothing. The helper consumes horizontal trackpad swipes
starting on the armed strip, including their momentum, so Helium doesn't also
scroll during the switch. Vertical scrolling passes through. Leaving
the strip for the page disarms switching until you touch the edge again. If the
next window's visible strip is under the stationary cursor, you can swipe again
without revisiting the edge. Closing a tab with its close button also keeps swiping
armed while the pointer stays on the strip.

While Helium is frontmost, **Command + `** visits each open Incognito
window once, then returns to the last focused regular window. If the pointer
stays over the vertical strip through the switch, you can swipe immediately
in the regular window without moving back to the edge. The shortcut does nothing
if there are no Incognito windows, and never opens one or substitutes a different
regular window if the return window has closed. Other apps keep their shortcut.

Run `sh install.sh` from a Git clone with Xcode installed. It installs the app
in `~/Applications` and a per-user LaunchAgent that starts it now and at login,
and restarts it if it exits. Allow **Helium Profile Helper** under **System
Settings > Privacy & Security > Accessibility**. If macOS asks to restart it,
run `launchctl kickstart -k "gui/$(id -u)/com.dev.Helium-Profile-Helper"`.

## Updates

Existing users need to pull this feature and run `sh install.sh` once. The
installed helper checks the public GitHub `main` branch on first launch and
every 24 hours after that, including across restarts. Multiple pushes between
checks produce one prompt for the latest commit. **Not Now** postpones the
prompt until the next daily check. No GitHub account or release tag is required.

**Update and Restart** downloads the displayed commit into a temporary checkout,
builds it with your local Xcode and signing configuration, verifies the app
signature and revision, and replaces the installed helper. The login agent
restarts it without closing Helium. Your original checkout is not changed.
Keep Xcode installed. Only approve updates if you trust the repository: building
a commit can run code from that commit. Local uncommitted changes to the installed
build are not preserved. For development, builds without an embedded Git revision
skip update checks.

## How it works

The agent runs independently of the Helium process and does not require opening
a helper window. Only the strip under the cursor needs to be reachable; overlapping
windows elsewhere do not cancel a swipe. The helper does not change macOS Screen
Time settings.

The [Helium 0.23.1 frameless implementation](https://github.com/imputnet/helium/blob/42bc6558925c5c9a07b01437bbdd6c7e577680b2/patches/helium/ui/layout/zen-mode.patch#L530-L544)
uses window-local `x < 6` for the left trigger, allows six points of outside
hover leeway, and gives the top trigger precedence. The trigger is **not** the
swipe zone: a switch requires an Accessibility hit inside the focused window's
left tab strip. A hidden strip or a web page at the same coordinates does not count.

The helper reads the standard Helium `Local State` profile names and matches
regular windows by their Chromium accessibility profile suffix. It skips closed
profiles and does not create windows. For swipes, Incognito windows are neither sources nor
destinations. Minimized windows are skipped, as are windows that cannot be
positively matched to the visible desktop. Unrecognized or ambiguous labels are not
selected; give profiles distinct names. A precision scrolling device emitting
the same phased events as a trackpad can also trigger a switch.

To uninstall, run `launchctl bootout "gui/$(id -u)/com.dev.Helium-Profile-Helper"`,
then remove `~/Library/LaunchAgents/com.dev.Helium-Profile-Helper.plist` and
`~/Applications/Helium Profile Helper.app`.
