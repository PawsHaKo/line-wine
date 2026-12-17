# Windows LINE on Omarchy (Hyprland) via Wine

A working recipe for running the **Windows desktop LINE** client on an Omarchy (Arch + Hyprland)
machine, plus every pitfall hit while getting there. It is written so that a coding agent (for example
Claude Code) can follow it. Clone this repo, open your agent in it, and say "install LINE following README.md".

Known-good combination (2026-11):

| Part | Version |
|---|---|
| Omarchy | 4.5.0-3 (Hyprland 0.56.2, **Lua config**: `~/.config/hypr/*.lua`, rules via `o.window`) |
| Wine | Kron4ek build **11.21 amd64-wow64** (not the distro `wine` package) |
| LINE | 26.6.0.4004 (official `LineInst.exe`) |
| IME | fcitx5 (Omarchy default), Chinese input through XWayland |

Files in this repo:

| File | Install to | Purpose |
|---|---|---|
| `bin/line-wine` | `~/.local/bin/` | Manager script: setup, install, sign, run, kill, pin, snapshot, fonts, dpi |
| `bin/line-audio-guard` | `~/.local/bin/` | Mutes LINE's broken call stream while an outgoing call rings (see pitfall 9) |
| `hypr/windows.lua` | `~/.config/hypr/windows.lua` (merge if it exists) | Window rules: Wine tray, LINE shadow windows (and rescuing file dialogs), fcitx5 X11 popup |
| `applications/line-wine.desktop` | `~/.local/share/applications/` | Launcher entry (set `Exec=` to the absolute path of `line-wine`) |
| `systemd/omarchy-fcitx5.service.d/xft-dpi.conf` | `~/.config/systemd/user/omarchy-fcitx5.service.d/` | Makes fcitx5's candidate popup readable in X11 apps on a scaled monitor |

## Notes for the agent doing the install

- **Check, don't assume.** Confirm the Omarchy version, Hyprland config format (Lua vs. `hyprland.conf`),
  monitor scale (`hyprctl monitors -j | jq '.[].scale'`) and Wine build before copying anything. If the
  machine uses `hyprland.conf` (hyprlang) instead of Lua, translate the rules in `hypr/windows.lua` to
  `windowrule` lines; the match keys and effects are the same.
- **Never edit `/usr/share/omarchy/`.** Put everything in `~/.config`, `~/.local`. Back up any config
  file before editing it.
- After touching Hyprland config, run `hyprctl reload` then `hyprctl configerrors` (must be empty).
  Window rules apply only to windows opened **after** the reload.
- **Do not use `pkill -f` / `pgrep -f` with a pattern that appears in your own shell command.** An agent's
  Bash tool runs the whole command as one `bash -c "..."` process, so the pattern matches the tool's own
  shell and kills it (exit 144). Use `line-wine kill`, or `pgrep -x <name>` plus a cmdline filter, or
  a `[l]ine` style pattern.
- `sudo` steps (pacman, `locale-gen`) usually can't run from an agent session without a TTY: give the
  exact command to the user to run in a terminal.
- Paths to `wine`, the prefix and state can be overridden with `LINE_WINE_DIR`, `LINE_PREFIX`, `LINE_LOCALE`.

## Install

### 1. Packages

```bash
sudo pacman -S --needed cabextract openssl jq zstd xorg-xprop noto-fonts-cjk \
  gst-libav gst-plugins-bad gst-plugins-ugly
yay -S osslsigncode                      # AUR; used to sign Wine's DLLs
# winetricks (newer than the repo copy is fine):
curl -Lo ~/.local/bin/winetricks https://raw.githubusercontent.com/Winetricks/winetricks/master/src/winetricks
chmod +x ~/.local/bin/winetricks
```

Optional, for a Traditional Chinese LINE UI: uncomment `zh_TW.UTF-8 UTF-8` in `/etc/locale.gen` and run
`sudo locale-gen`. `line-wine` only sets the locale for Wine, and only if it is generated. For another
language set `LINE_LOCALE` (e.g. `ja_JP.UTF-8`).

### 2. Wine runner

```bash
mkdir -p ~/.local/share/wine-runners && cd ~/.local/share/wine-runners
curl -LO https://github.com/Kron4ek/Wine-Builds/releases/download/11.21/wine-11.21-amd64-wow64.tar.xz
curl -LO https://github.com/Kron4ek/Wine-Builds/releases/download/11.21/sha256sums.txt
grep wine-11.21-amd64-wow64.tar.xz sha256sums.txt | sha256sum -c -
tar xf wine-11.21-amd64-wow64.tar.xz
```

### 3. Scripts, prefix, LINE

```bash
install -m755 bin/line-wine bin/line-audio-guard ~/.local/bin/
line-wine setup                          # prefix, cjkfonts, font fixes, DPI, signs all DLLs
line-wine winetricks -q vcrun2022        # required, see pitfall 4
line-wine sign                           # re-sign after every winetricks run
curl -Lo ~/Downloads/LineInst.exe https://desktop.line-scdn.net/win/new/LineInst.exe
line-wine install                        # runs the installer; it may close and reopen while updating
line-wine run                            # log in (QR code or email)
```

`line-wine sign` reports about 41 "unsignable" files. They are 16-bit stubs and harmless.

### 4. Desktop integration

```bash
cp applications/line-wine.desktop ~/.local/share/applications/
sed -i "s#^Exec=.*#Exec=$HOME/.local/bin/line-wine run#" ~/.local/share/applications/line-wine.desktop

# Hyprland rules: copy hypr/windows.lua to ~/.config/hypr/ (merge if one exists), then load it from
# ~/.config/hypr/hyprland.lua after the other user files, e.g. after require("hypr.autostart") add:
#   require("hypr.windows")
hyprctl reload; hyprctl configerrors

# fcitx5 popup size for X11 apps. Change 168 to roughly 96 x your monitor scale (or a bit more).
mkdir -p ~/.config/systemd/user/omarchy-fcitx5.service.d
cp systemd/omarchy-fcitx5.service.d/xft-dpi.conf ~/.config/systemd/user/omarchy-fcitx5.service.d/
systemctl --user daemon-reload && systemctl --user restart omarchy-fcitx5.service
```

### 5. Once it works: freeze it

```bash
line-wine kill
line-wine pin          # disables LineUpdater.exe so a LINE update can't break a working setup
line-wine snapshot     # tar of the whole prefix in ~/.local/share/wine-line-snapshots/
```

Restore with `line-wine restore <file>`. To update LINE later: `unpin`, let it update, test, `pin`, `snapshot`.

## Pitfalls (symptom → cause → fix)

Every fix below is already built into the files in this folder. This list explains why each one exists, so
nobody removes it by accident.

1. **LINE won't run on stock Wine.**
   LINE 26.x checks the Authenticode signer of the system DLLs it loads and wants "Microsoft Windows"
   (workaround from the Bahamut forum, see References).
   → `line-wine sign` makes a local self-signed cert with `CN=Microsoft Windows`
   (`~/.local/share/wine-line-state/`, never leaves the machine) and signs every DLL in
   `system32`/`syswow64` with `osslsigncode`.
   **Re-sign after any Wine upgrade or winetricks run.** `line-wine run` re-signs automatically when
   the Wine version changes.

2. **Signed DLLs silently revert to unsigned on Wine 11.x.**
   Wine queues replacements for DLLs that were loaded during `wineboot` in `PendingFileRenameOperations`
   and applies the original copies on the next start.
   → `sign` runs `wineboot -r` until that queue is empty, then signs, up to 3 passes.

3. **LINE crashes as soon as text with emoji renders.**
   LINE's Qt GDI font engine crashes on color emoji fonts such as Noto Color Emoji.
   → Wine gets its own fontconfig view with color fonts removed (`fc-list ':color=False'`), through
   `FONTCONFIG_FILE`. The side effect: emoji show as □ (see Open issues).

4. **Abort mentioning `msvcp140_2` / `__std_smf_cyl_bessel_i`.**
   Wine's builtin msvcp140_2 doesn't implement this function.
   → `line-wine winetricks -q vcrun2022`, then `line-wine sign`.

5. **Ugly or bitmap-looking fonts, wrong CJK glyphs.**
   LINE asks for Segoe UI and Microsoft JhengHei UI, and winetricks `cjkfonts` maps Arial Unicode MS to
   Unifont.
   → Registry font replacements to Noto Sans CJK TC (`line-wine fonts`), plus grayscale font smoothing.

6. **LINE is tiny on a scaled monitor.**
   Omarchy sets XWayland `force_zero_scaling`, so X11 apps draw at raw pixels.
   → Wine DPI = 96 × Hyprland scale (`line-wine dpi`, or `line-wine dpi 154` for an explicit value).
   Restart LINE afterwards.

7. **Maximize and title-bar glitches.**
   → `Decorated=N` for LINE.exe, so LINE draws its own frame.

8. **Chinese IME (fcitx5) problems in LINE.**
   - *No IME at all:* `line-wine` exports `XMODIFIERS=@im=fcitx` and the `*_IM_MODULE` variables.
   - *The candidate popup gets tiled and squeezes LINE.* fcitx5's popup for X11 apps is an ordinary
     X window titled "Fcitx5 Input Window" with a malformed class (`fcitx\0fcit`). A title-based rule
     did **not** work.
     → Float it by class `^fcitx` with no focus, shadow, border or animation (`hypr/windows.lua`).
   - *The popup is tiny.* Same zero-scaling cause as pitfall 6.
     → The systemd drop-in sets the X root `Xft.dpi` before fcitx5 starts. fcitx5's own
     `PerScreenDPI` option had no effect.
   - *The popup appears in a stale spot right after resizing LINE.* It corrects itself once Wine
     catches up. Clicking elsewhere in LINE and back also fixes it.

9. **Long loud beep while an outgoing call rings.**
   Recorded per stream: LINE's call process (`LineCall.exe`) opens two playback streams while ringing:
   - a 16 kHz mono s16 stream, the ringback melody, which is always fine;
   - a 48 kHz float stream for the call audio, which *sometimes* outputs about 10 s of samples
     pinned at full scale.

   This happened on Wine 11.21 and 11.0 alike. The root cause is not known; it would need deep tracing
   of Wine's WASAPI/winepulse layer. `PULSE_LATENCY_MSEC=60` (set by `line-wine`) was an earlier attempt
   and is not the fix.

   → `line-audio-guard`, started by `line-wine run`. It reacts to `pactl subscribe` stream events and moves
   streams with `pactl move-sink-input`; it never captures audio. While a LineCall `s16le 1ch 16000Hz`
   stream exists, it parks LineCall float streams on a null sink (`line_quarantine`). A new float stream is
   also held 1.5 s while it waits for the ringback to appear, and streams are released when ringing ends.
   Log: `~/.local/share/wine-line-state/audio-guard.log`. It exits after wineserver is gone, checked
   on its next audio event, and it leaves nothing parked.

10. **A small empty window appears at the top-left.**
    It is Wine's system tray (an untitled `explorer.exe` window). Hyprland has no XEmbed tray, and Wine
    has no StatusNotifierItem support.
    → Hidden on `special:wine-tray`. **Consequence:** there is no tray icon. When LINE's main window is
    closed, reopen it from the launcher.

11. **Big black blocks over and around LINE.**
    LINE draws its drop shadow as 8 untitled DIALOG windows (17px strips and corners, transient for the
    LINE window). Under XWayland they show up black. On an Omarchy **floating-mode workspace**, the mode's
    open rule also resizes each of them to 1100×760, so they bury LINE.
    → Rule: `class ^line\.exe$, title ^$` goes to `special:wine-tray silent`. After LINE moves, the
    strips may come back at their true thin size, and when LINE goes to another workspace they can
    stay behind on the old one as stray thin lines. A handler in `hypr/windows.lua` sweeps them up:
    on window open, move, focus and workspace-switch events, any untitled line.exe window at most
    40 px thick on a normal workspace is moved back to `special:wine-tray`.
    **Don't add `float = true` to that rule.** Omarchy's `o.window` would then exclude *every*
    `line.exe` window and *every* untitled window from floating-mode workspaces. If some LINE popup ever
    fails to appear, suspect this rule first.

12. **"Save as" on a shared file does nothing.**
    LINE's Save As / Open file dialog also maps untitled, with the same class and window type as the
    shadows. The rule in pitfall 11 therefore parked it on the hidden workspace. Window rules can't
    see X size hints, but a parked window keeps its own size, and shadows are at most ~11 px thick.
    → A `hl.on("window.open")` handler in `hypr/windows.lua` brings any untitled line.exe window
    larger than 40 px on both sides back to the active workspace, clears `no_focus` with
    `hl.dsp.window.set_prop`, and focuses it. (On a hyprlang `hyprland.conf` setup there is no
    equivalent hook; use a small `socket2` event listener instead.)

13. **Links open in the "wrong" browser.**
    Wine passes URLs to `winebrowser`, then `xdg-open`, which uses the system default browser. Fix the
    system default (`omarchy default browser <name>`), not Wine.

## Open issues

- **Emoji show as □ in LINE** (a consequence of pitfall 3). Install a monochrome emoji font, e.g.
  `yay -S font-symbola`, then run `line-wine fonts` (it maps Segoe UI Emoji/Symbol to Symbola when
  present). Not yet tested.
- Call-beep root cause unknown; the guard is a workaround (pitfall 9).
- Tray icon unreachable (pitfall 10).

## Manager commands

```
line-wine setup | install [exe] | sign [--force] | run | kill | pin | unpin
line-wine snapshot | restore <file> | winetricks ... | fonts | dpi [n]
```

Layout: Wine `~/.local/share/wine-runners/wine-11.21-amd64-wow64`, prefix `~/.local/share/wine-line`,
state (cert, font view, logs) `~/.local/share/wine-line-state`, snapshots `~/.local/share/wine-line-snapshots`.

## Uninstall

```bash
line-wine kill
rm -rf ~/.local/share/wine-line ~/.local/share/wine-line-state ~/.local/share/wine-line-snapshots \
       ~/.local/share/wine-runners/wine-11.21-amd64-wow64 ~/.cache/wine-line
rm ~/.local/bin/line-wine ~/.local/bin/line-audio-guard ~/.local/share/applications/line-wine.desktop
pactl list short modules | awk '/sink_name=line_quarantine/ {print $1}' | xargs -r -n1 pactl unload-module
# then remove the LINE / explorer.exe / fcitx rules from ~/.config/hypr/windows.lua and the xft-dpi.conf drop-in
```

## References

- ivonblog: LINE on Linux with Bottles: https://ivonblog.com/posts/linux-bottles-install-line/
- Bahamut forum, DLL-signing workaround: https://forum.gamer.com.tw/Co.php?bsn=60030&sn=2550747
- xullul/line-linux (an automated take on the same approach; read as reference, not run): https://github.com/xullul/line-linux
- Kron4ek Wine builds: https://github.com/Kron4ek/Wine-Builds

## License

MIT, see `LICENSE`. LINE is a product of LY Corporation; this repo contains no LINE or Microsoft code, only scripts that set up Wine and install the official client.
