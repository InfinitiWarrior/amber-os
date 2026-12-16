-- AmberOS live session, Hyprland 0.57
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.env("TERMINAL", "kitty")
hl.env("BROWSER", "firefox")
hl.env("EDITOR", "nvim")
hl.env("VISUAL", "nvim")
hl.env("XCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")

hl.config({
    input = {
        kb_layout = "us", follow_mouse = 1,
        touchpad = { natural_scroll = true, tap_to_click = true },
    },
    general = {
        gaps_in = 4, gaps_out = 8, border_size = 2,
        layout = "dwindle", resize_on_border = true,
        col = {
            active_border = { colors = { "rgba(89b4faee)", "rgba(74c7ecee)" }, angle = 45 },
            inactive_border = "rgba(313244ee)",
        },
    },
    -- Keep the live desktop light on virtual GPUs.
    decoration = {
        rounding = 6, inactive_opacity = 0.95,
        blur = { enabled = false }, shadow = { enabled = false },
    },
    animations = { enabled = false },
    cursor = { no_hardware_cursors = true },
    misc = {
        disable_hyprland_logo = true, disable_splash_rendering = true,
        disable_watchdog_warning = true, -- amber-desktop.service owns recovery
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

hl.on("hyprland.start", function()
    hl.exec_cmd("swaybg -i /usr/share/amber/wallpaper.svg -m fill")
    hl.exec_cmd("waybar")
    hl.exec_cmd("mako")
    hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
    hl.exec_cmd("nm-applet --indicator")
end)

hl.window_rule({
    name = "desktop-controls",
    match = { class = "^(pavucontrol|org.pulseaudio.pavucontrol|nm-connection-editor)$" },
    float = true, center = true, size = "800 600",
})
hl.window_rule({
    name = "dialogs", match = { title = "^(Open File|Save As|Print|Properties)$" },
    float = true,
})

local function launch(keys, command)
    hl.bind("SUPER + " .. keys, hl.dsp.exec_cmd(command))
end
launch("Return", "kitty")
launch("SHIFT + Return", "kitty -e fish")
launch("E", "thunar")
launch("B", "firefox")
launch("R", "wofi --show drun")
launch("space", "wofi --show drun")
launch("ALT + space", "rofi -show drun")
launch("SHIFT + R", "hyprctl reload")
launch("SHIFT + X", "amber-power")
hl.bind("SUPER + M", hl.dsp.exit())
hl.bind("SUPER + SHIFT + E", hl.dsp.exit())
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + F", hl.dsp.window.fullscreen())
hl.bind("SUPER + SHIFT + space", hl.dsp.window.float({ action = "toggle" }))
hl.bind("SUPER + CTRL + space", hl.dsp.group.toggle())
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

local directions = {
    left = { key = "H", x = -50, y = 0 }, right = { key = "L", x = 50, y = 0 },
    up = { key = "K", x = 0, y = -50 }, down = { key = "J", x = 0, y = 50 },
}
for direction, step in pairs(directions) do
    hl.bind("SUPER + " .. step.key, hl.dsp.focus({ direction = direction }))
    hl.bind("SUPER + " .. direction, hl.dsp.focus({ direction = direction }))
    hl.bind("SUPER + SHIFT + " .. direction, hl.dsp.window.move({ direction = direction }))
    hl.bind("SUPER + CTRL + " .. direction,
        hl.dsp.window.resize({ x = step.x, y = step.y, relative = true }), { repeating = true })
end
for i = 1, 10 do
    local key = i % 10
    hl.bind("SUPER + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
hl.bind("SUPER + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind("SUPER + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

local region = 'area=$(slurp) && grim -g "$area" -'
hl.bind("Print", hl.dsp.exec_cmd(region .. " | wl-copy"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("grim - | wl-copy"))
launch("Print", 'mkdir -p ~/Pictures/Screenshots && ' .. region .. ' > ~/Pictures/Screenshots/$(date +%Y%m%d_%H%M%S).png')
launch("SHIFT + Print", region .. " | swappy -f -")

for key, command in pairs({
    AudioRaiseVolume = "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+",
    AudioLowerVolume = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",
    MonBrightnessUp = "brightnessctl set 5%+",
    MonBrightnessDown = "brightnessctl set 5%-",
}) do
    hl.bind("XF86" .. key, hl.dsp.exec_cmd(command), { repeating = true })
end
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"))
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"))
