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

-- That rule also catches LINE's real dialogs: the Save As / Open file dialog maps untitled too, with
-- the same class and type as the shadows. Window rules can't see X size hints, but parked windows
-- keep their own size (the floating-mode resize no longer matches them), so tell them apart by
-- size: shadows are at most 17 device px (~11 px) thick, dialogs are far bigger. Bring those back
-- to the current workspace, focusable, and focus them.
local LINE_SHADOW_MAX = 40
hl.on("window.open", function(window)
  if window.class ~= "line.exe" or window.title ~= "" then
    return
  end
  local ws, size = window.workspace, window.size
  if not ws or ws.name ~= "special:wine-tray" or not size then
    return
  end
  if size.x <= LINE_SHADOW_MAX or size.y <= LINE_SHADOW_MAX then
    return
  end
  local target = hl.get_active_workspace()
  if not target or target.special then
    return
  end
  hl.dispatch(hl.dsp.window.move({ workspace = tostring(target.id), window = window }))
  hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "no_focus", value = "0" }))
  hl.dispatch(hl.dsp.focus({ window = window }))
end)

-- The open rule only parks shadows when they first map. When LINE later moves or re-lays out its
-- window to another workspace, the shadows can stay behind on the old one as thin vertical and
-- horizontal lines with nothing under them. After window events, sweep
-- any thin untitled line.exe window that is not on a special workspace back to the tray. Only thin
-- ones (<= LINE_SHADOW_MAX on a side), so real dialogs rescued above are left alone.
local line_sweep_pending = false
local function park_line_shadows()
  line_sweep_pending = false
  for _, w in ipairs(hl.get_windows({ class = "line.exe" }) or {}) do
    local ws, size = w.workspace, w.size
    if w.class == "line.exe" and w.title == "" and ws and not ws.special and size
      and (size.x <= LINE_SHADOW_MAX or size.y <= LINE_SHADOW_MAX) then
      hl.dispatch(hl.dsp.window.move({ workspace = "special:wine-tray", window = "address:" .. w.address, follow = false }))
    end
  end
end
local function schedule_line_sweep()
  if line_sweep_pending then
    return
  end
  line_sweep_pending = true
  hl.timer(park_line_shadows, { timeout = 200, type = "oneshot" })
end
for _, ev in ipairs({ "window.open", "window.move_to_workspace", "window.active", "workspace.active" }) do
  hl.on(ev, schedule_line_sweep)
end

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
