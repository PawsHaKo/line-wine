-- Window rules for Windows LINE under Wine (and fcitx5 popups in X11 apps).

-- Wine (LINE via ~/.local/bin/line-wine) has no StatusNotifierItem support, so with no XEmbed
-- tray on Hyprland its tray icon shows up as a small untitled explorer.exe window at the
-- top-left. Park it on a hidden special workspace, and never focus it (focusing it would open
-- that workspace and pull the next LINE window onto it). Reopen LINE from the launcher.
o.window({ class = "^explorer\\.exe$", title = "^$" }, { workspace = "special:wine-tray silent", no_initial_focus = true, no_focus = true })

-- LINE draws its drop shadow as 8 untitled, unfocusable dialog windows (17px strips and corners,
-- transient for the LINE window). They show up black under XWayland, and on a floating-mode
-- workspace Omarchy's open rule also resizes each one to 1100x760, so they bury LINE in black
-- blocks. They are purely cosmetic: park them on the same hidden special workspace.
-- Deliberately no `float = true` here: o.window would then exclude every line.exe window and every
-- untitled window from the floating-mode open rule.
o.window({ class = "^line\\.exe$", title = "^$" }, { workspace = "special:wine-tray silent", no_initial_focus = true, no_focus = true })

-- fcitx5's candidate popup for X11/XWayland apps (Wine LINE etc.) is an ordinary X window titled
-- "Fcitx5 Input Window", class "fcitx\0fcit" (malformed). A title rule did not take effect (likely
-- the title is set after mapping), so match the class prefix. Unruled it gets tiled
-- and squeezes the app being typed in. Float it, never focus it, and let fcitx5 place it at the cursor.
o.window({ class = "^fcitx" }, {
  float = true,
  no_focus = true,
  no_initial_focus = true,
  no_shadow = true,
  no_blur = true,
  no_anim = true,
  border_size = 0,
})
