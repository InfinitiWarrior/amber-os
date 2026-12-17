-- AmberOS desktop, Hyprland 0.57
-- Palette: amber #FF9A17, gold #FFAC37, accent #FFBB6A, ridge #DE5E0C,
-- window #171720, title bar #272732, text #E6E5F6, black #080705.
-- Check edits with: Hyprland --verify-config -c ~/.config/hypr/hyprland.lua

local function succeeds(cmd)
    -- Hyprland reaps its children, so os.execute always looks like a failure.
    local pipe = io.popen(cmd .. " >/dev/null 2>&1 && echo yes")
    local ok = pipe ~= nil and pipe:read("l") == "yes"
    if pipe then pipe:close() end
    return ok
end

-- Keyboard: the layout picked in the bar, else the one chosen at install.
local function keyboard()
    local function find(path, pattern)
        local file = io.open(path)
        if not file then return nil end
        local value = file:read("a"):match(pattern)
        file:close()
        return value ~= "" and value or nil
    end
    local picked = find(os.getenv("HOME") .. "/.config/hypr/keyboard", "^([%w_]+)")
    if picked then return picked, "" end
    local system = "/etc/X11/xorg.conf.d/00-keyboard.conf"
    return find(system, '"XkbLayout"%s+"([%w_,]+)"') or "us", find(system, '"XkbVariant"%s+"([%w_,-]+)"') or ""
end
local kb_layout, kb_variant = keyboard()

local live = succeeds("test -d /run/archiso")
-- amber-desktop exports this when VMware needs Mesa software rendering.
local software = os.getenv("MESA_LOADER_DRIVER_OVERRIDE") == "kms_swrast"
-- Blur and shadows are expensive on virtual GPUs. Animations stay unless
-- every frame is drawn on the CPU.
local light = software or succeeds("systemd-detect-virt --quiet")

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.env("TERMINAL", "kitty")
hl.env("BROWSER", "firefox")
hl.env("EDITOR", "nvim")
hl.env("VISUAL", "nvim")
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct")  -- qt5ct and qt6ct both register this key
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
-- Dark colors for nmtui, the Wi-Fi window behind the network icon.
hl.env("NEWT_COLORS", "root=white,black window=white,black border=yellow,black shadow=black,black title=yellow,black"
    .. " label=white,black button=black,yellow actbutton=black,yellow compactbutton=yellow,black"
    .. " listbox=white,black actlistbox=black,yellow actsellistbox=black,yellow sellistbox=yellow,black"
    .. " entry=white,black checkbox=white,black actcheckbox=black,yellow textbox=white,black")

hl.config({
    input = {
        kb_layout = kb_layout, kb_variant = kb_variant, follow_mouse = 1,
        repeat_rate = 35, repeat_delay = 250,
        touchpad = { natural_scroll = true, tap_to_click = true, disable_while_typing = true },
    },
    general = {
        gaps_in = 5, gaps_out = 12, border_size = 2,
        layout = "dwindle", resize_on_border = true,
        col = {
            active_border = { colors = { "rgba(ffac37ff)", "rgba(ff9a17ff)", "rgba(de5e0cff)" }, angle = 45 },
            inactive_border = "rgba(272732cc)",
        },
        snap = { enabled = true },
    },
    decoration = {
        rounding = 10, rounding_power = 2.5,
        active_opacity = 1.0, inactive_opacity = 0.96,
        dim_special = 0.45,
        shadow = {
            enabled = not light, range = 22, render_power = 3,
            color = "rgba(de5e0c40)", color_inactive = "rgba(08070599)",
        },
        blur = {
            enabled = not light, size = 7, passes = 3,
            noise = 0.02, contrast = 1.0, brightness = 0.9,
            vibrancy = 0.25, popups = true, special = true,
        },
    },
    animations = { enabled = not software },
    group = {
        col = {
            border_active = "rgba(ffbb6aff)", border_inactive = "rgba(272732cc)",
            border_locked_active = "rgba(de5e0cff)", border_locked_inactive = "rgba(481406cc)",
        },
        groupbar = {
            font_family = "JetBrainsMono Nerd Font", font_size = 11, height = 18,
            gradients = true, rounding = 6,
            text_color = "rgba(080705ff)", text_color_inactive = "rgba(aaa9b7ff)",
            col = { active = "rgba(ff9a17ee)", inactive = "rgba(272732ee)",
                    locked_active = "rgba(de5e0cee)", locked_inactive = "rgba(481406ee)" },
        },
    },
    dwindle = { preserve_split = true },
    cursor = {
        no_hardware_cursors = true,
        hide_on_key_press = true, inactive_timeout = 8,
    },
    misc = {
        disable_hyprland_logo = true, disable_splash_rendering = true,
        disable_watchdog_warning = true, -- amber-desktop.service owns recovery
        background_color = "rgb(080705)",
        focus_on_activate = true,
        enable_swallow = true, swallow_regex = "^(kitty)$",
        close_special_on_empty = true,
        animate_manual_resizes = false,
    },
    binds = { allow_workspace_cycles = true },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Animations: quick and springy, never in the way.
hl.curve("amberOut", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
hl.curve("amberSoft", { type = "bezier", points = { { 0.4, 0 }, { 0.2, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.animation({ leaf = "global", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4, bezier = "amberOut", style = "popin 85%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.5, bezier = "amberSoft", style = "popin 85%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, bezier = "amberOut" })
hl.animation({ leaf = "border", enabled = true, speed = 6, bezier = "amberOut" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 60, bezier = "linear", style = "loop" })
hl.animation({ leaf = "fade", enabled = true, speed = 3, bezier = "amberSoft" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3, bezier = "amberOut", style = "slide" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 2, bezier = "amberSoft", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "amberOut", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "amberOut", style = "slidevert" })

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Frosted shell surfaces.
hl.layer_rule({
    name = "frosted-shell",
    match = { namespace = "^(waybar|wofi|rofi|swaync-control-center|swaync-notification-window|swayosd)$" },
    blur = true, ignore_alpha = 0.3,
})
hl.layer_rule({ name = "no-anim-selection", match = { namespace = "^(selection|hyprpicker)$" }, no_anim = true })

hl.on("hyprland.start", function()
    hl.exec_cmd("amber-wallpaper")
    hl.exec_cmd("waybar")
    -- As a service, so a D-Bus request at login cannot start a second copy.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP PATH;"
        .. " systemctl --user start swaync.service")
    hl.exec_cmd("amber-alerts")
    hl.exec_cmd("swayosd-server")
    hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
    -- Wi-Fi password prompts and alerts. Waybar hides its duplicate tray icon.
    hl.exec_cmd("nm-applet")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("wl-clip-persist --clipboard regular")
    hl.exec_cmd("xdg-user-dirs-update")
    -- GTK4/libadwaita read these through the settings portal.
    hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme prefer-dark;"
        .. " gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark;"
        .. " gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark;"
        .. " gsettings set org.gnome.desktop.interface cursor-theme Adwaita;"
        .. " gsettings set org.gnome.desktop.interface font-name 'Inter 10';"
        .. " gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrainsMono Nerd Font 10'")
    if not live then hl.exec_cmd("hypridle") end
    -- One-time hint on first login.
    hl.exec_cmd("test -e ~/.cache/amber-welcomed || { sleep 4; notify-send -a AmberOS -i /usr/share/amber/logo.svg"
        .. " 'Welcome to AmberOS' 'Super+F1 lists every shortcut and Super+Space opens apps. Click the keyboard in the bar to change your layout.'"
        .. " && mkdir -p ~/.cache && touch ~/.cache/amber-welcomed; }")
end)

-- Hold back notification popups while the screen is shared or recorded, so
-- private messages stay private. Screenshots end before the delay is over.
local shares = 0
hl.on("screenshare.state", function(active)
    shares = math.max(0, shares + (active and 1 or -1))
    if shares == 0 then
        hl.exec_cmd("swaync-client -Ir screenshare -sw")
    else
        hl.timer(function()
            if shares > 0 then hl.exec_cmd("swaync-client -Ia screenshare -sw") end
        end, { timeout = 1500, type = "oneshot" })
    end
end)

-- Window rules
hl.window_rule({
    name = "desktop-controls",
    match = { class = "^(pavucontrol|org.pulseaudio.pavucontrol|nm-connection-editor|nwg-look|qt5ct|qt6ct|kvantummanager|blueman-manager)$" },
    float = true, center = true, size = "860 600",
})
hl.window_rule({
    name = "dialogs",
    match = { title = "^(Open File|Open Folder|Save As|Save File|Print|Properties|File Operation Progress|Confirm to replace files)$" },
    float = true, center = true,
})
hl.window_rule({
    name = "small-utilities",
    match = { class = "^(org.gnome.FileRoller|file-roller|xdg-desktop-portal-gtk|com.gabm.satty|swappy)$" },
    float = true, center = true,
})
hl.window_rule({
    name = "polkit",
    match = { class = "^(polkit-gnome-authentication-agent-1)$" },
    float = true, center = true, pin = true,
})
hl.window_rule({
    name = "picture-in-picture",
    match = { title = "^(Picture-in-Picture)$" },
    float = true, pin = true, keep_aspect_ratio = true,
    size = "480 270", move = "monitor_w-500 monitor_h-290",
})
hl.window_rule({ name = "no-idle-fullscreen", match = { class = ".*" }, idle_inhibit = "fullscreen" })
hl.window_rule({ name = "suppress-maximize", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
    name = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})
hl.window_rule({
    name = "popup-terminal", match = { class = "^(amber-popup)$" },
    float = true, center = true, size = "720 520",
})
hl.window_rule({
    name = "scratch-terminal",
    match = { class = "^(amber-scratch)$" },
    float = true, size = "monitor_w*0.6 monitor_h*0.55", move = "monitor_w*0.2 monitor_h*0.07",
})
hl.on("workspace.created", function(ws)
    if ws.name == "special:terminal" and ws.is_empty then hl.exec_cmd("kitty --class amber-scratch") end
end)

-- Keybinds. Every bind with a description shows up in Super+F1.
local function bind(keys, dispatcher, desc, opts)
    opts = opts or {}
    opts.description = desc
    hl.bind(keys, dispatcher, opts)
end
local function launch(keys, command, desc, opts)
    bind("SUPER + " .. keys, hl.dsp.exec_cmd(command), desc, opts)
end

launch("Return", "kitty", "Terminal")
launch("SHIFT + Return", "kitty -e fish", "Terminal with Fish")
launch("E", "thunar", "File manager")
launch("B", "firefox", "Browser")
launch("R", "wofi --show drun", "App launcher")
launch("space", "wofi --show drun", "App launcher")
launch("ALT + space", "rofi -show drun", "App launcher (Rofi)")
launch("Tab", "rofi -show window", "Window switcher")
launch("V", "amber-clipboard", "Clipboard history")
launch("SHIFT + V", "amber-clipboard delete", "Delete clipboard entry")
launch("CTRL + V", "amber-clipboard wipe", "Clear clipboard history")
launch("N", "swaync-client -t -sw", "Notification center")
launch("SHIFT + N", "swaync-client -d -sw", "Toggle do not disturb")
launch("ALT + N", "swaync-client --hide-all -sw", "Dismiss notification popups")
launch("O", "swaync-client --action-default -sw", "Open the latest notification")
launch("CTRL + N", "amber-nightlight", "Toggle night light")
launch("SHIFT + C", "c=$(hyprpicker -a -f hex) && notify-send -u low -a AmberOS -i color-select 'Color copied' \"$c\"",
    "Color picker (copies hex)")
launch("W", "pkill -SIGUSR1 waybar", "Show or hide the bar")
hl.bind("SUPER + slash", hl.dsp.exec_cmd("amber-keybinds"))  -- only where / needs no Shift
launch("F1", "amber-keybinds", "Show keybinds")
launch("Escape", "amber-lock", "Lock screen")
launch("SHIFT + R", "hyprctl reload", "Reload Hyprland")
launch("SHIFT + X", "amber-power", "Session menu")
bind("SUPER + M", hl.dsp.exit(), "Log out")
bind("SUPER + SHIFT + E", hl.dsp.exit(), "Log out")

bind("SUPER + Q", hl.dsp.window.close(), "Close window")
bind("SUPER + F", hl.dsp.window.fullscreen(), "Fullscreen")
bind("SUPER + SHIFT + space", hl.dsp.window.float({ action = "toggle" }), "Toggle floating")
bind("SUPER + SHIFT + P", hl.dsp.window.pin(), "Pin floating window")
bind("SUPER + C", hl.dsp.window.center(), "Center floating window")
bind("SUPER + P", hl.dsp.window.pseudo(), "Pseudo-tile")
bind("SUPER + T", hl.dsp.layout("togglesplit"), "Toggle split direction")
bind("SUPER + CTRL + space", hl.dsp.group.toggle(), "Toggle window group")
bind("SUPER + ALT + L", hl.dsp.group.next(), "Next window in group")
bind("SUPER + ALT + H", hl.dsp.group.prev(), "Previous window in group")
bind("SUPER + mouse:272", hl.dsp.window.drag(), "Drag window", { mouse = true })
bind("SUPER + mouse:273", hl.dsp.window.resize(), "Resize window", { mouse = true })

local directions = {
    left = { key = "H", x = -50, y = 0 }, right = { key = "L", x = 50, y = 0 },
    up = { key = "K", x = 0, y = -50 }, down = { key = "J", x = 0, y = 50 },
}
for direction, step in pairs(directions) do
    hl.bind("SUPER + " .. step.key, hl.dsp.focus({ direction = direction }))
    bind("SUPER + " .. direction, hl.dsp.focus({ direction = direction }), "Focus " .. direction)
    bind("SUPER + SHIFT + " .. direction, hl.dsp.window.move({ direction = direction }), "Move window " .. direction)
    bind("SUPER + CTRL + " .. direction,
        hl.dsp.window.resize({ x = step.x, y = step.y, relative = true }), "Resize " .. direction, { repeating = true })
end
for i = 1, 10 do
    local key = i % 10
    hl.bind("SUPER + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
-- By position: ` on US keyboards, | on Norwegian ones.
bind("SUPER + code:49", hl.dsp.focus({ workspace = "previous" }), "Previous workspace")
bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "e+1" }), "Next workspace")
bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "e-1" }), "Previous workspace")
bind("SUPER + S", hl.dsp.workspace.toggle_special("magic"), "Scratchpad")
bind("SUPER + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), "Send window to scratchpad")
bind("SUPER + D", hl.dsp.workspace.toggle_special("terminal"), "Drop-down terminal")

bind("Print", hl.dsp.exec_cmd("amber-screenshot region"), "Screenshot region to clipboard")
bind("SHIFT + Print", hl.dsp.exec_cmd("amber-screenshot screen"), "Screenshot screen to clipboard")
launch("Print", "amber-screenshot save", "Screenshot region to file")
launch("SHIFT + Print", "amber-screenshot edit", "Screenshot region and annotate")

-- Media keys go through SwayOSD so every change shows an on-screen meter.
for key, args in pairs({
    AudioRaiseVolume = "--output-volume raise",
    AudioLowerVolume = "--output-volume lower",
    MonBrightnessUp = "--brightness raise",
    MonBrightnessDown = "--brightness lower",
}) do
    hl.bind("XF86" .. key, hl.dsp.exec_cmd("swayosd-client " .. args), { repeating = true, locked = true })
end
for key, command in pairs({
    AudioMute = "swayosd-client --output-volume mute-toggle",
    AudioMicMute = "swayosd-client --input-volume mute-toggle",
    AudioPlay = "playerctl play-pause", AudioPause = "playerctl play-pause",
    AudioNext = "playerctl next", AudioPrev = "playerctl previous",
}) do
    hl.bind("XF86" .. key, hl.dsp.exec_cmd(command), { locked = true })
end

-- Per-user additions that survive dotfile updates.
local extra = os.getenv("HOME") .. "/.config/hypr/local.lua"
if succeeds("test -f " .. extra) then dofile(extra) end
