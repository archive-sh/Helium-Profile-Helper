[README.md](https://github.com/user-attachments/files/36267373/README.md)
# Helium Profile Helper

A windowless macOS agent for Helium's left vertical tab strip. With Helium active,
touch the window's left edge, move onto the visible strip and swipe horizontally
with two fingers. Left selects the previous open profile in picker order; right
selects the next. The order wraps. Normal scrolling is not intercepted. Leaving
the strip for the page disarms switching until you touch the edge again.

Run `sh install.sh` from this checkout with Xcode installed. It installs the app
in `~/Applications` and a per-user LaunchAgent that starts it now and at login,
and restarts it if it exits. Allow **Helium Profile Helper** under **System
Settings > Privacy & Security > Accessibility**. If macOS asks to restart it,
run `launchctl kickstart -k "gui/$(id -u)/com.dev.Helium-Profile-Helper"`.

The agent runs independently of the Helium process and does not require opening
a helper window. It respects Screen Time. For use during Downtime, the person
managing Screen Time can add Helium and the helper to **Always Allowed**.

The [Helium 0.23.1 frameless implementation](https://github.com/imputnet/helium/blob/42bc6558925c5c9a07b01437bbdd6c7e577680b2/patches/helium/ui/layout/zen-mode.patch#L530-L544)
uses window-local `x < 6` for the left trigger, allows six points of outside
hover leeway, and gives the top trigger precedence. The trigger is **not** the
swipe zone: a switch requires an Accessibility hit inside the focused window's
left tab strip. A hidden strip or a web page at the same coordinates does not count.

The helper reads the standard Helium `Local State` profile order and matches
regular windows by their Chromium accessibility profile suffix. It skips closed
profiles and does not create windows. Incognito windows are neither sources nor
destinations. Multiple regular windows of one profile count as one stop; if only
one regular profile is open, swiping does nothing. Unrecognized or ambiguous labels are not
selected; give profiles distinct names. A precision scrolling device emitting
the same phased events as a trackpad can also trigger a switch.

To uninstall, run `launchctl bootout "gui/$(id -u)/com.dev.Helium-Profile-Helper"`,
then remove `~/Library/LaunchAgents/com.dev.Helium-Profile-Helper.plist` and
`~/Applications/Helium Profile Helper.app`.
