-- Wrapper around upstream /etc/greetd/hyprland-greeter-config.lua that mirrors
-- all connected displays onto the primary display so sysc-greet is visible in clamshell mode.
-- Keeps the upstream config untouched so pacman upgrades apply cleanly.

pcall(function()
    local current_primary = nil
    local sync_timer = nil

    local function focus_greeter(primary)
        local windows = hl.get_windows()
        local win = windows[1]
        if win and win.workspace and (not primary.active_workspace or primary.active_workspace.id ~= win.workspace.id) then
            primary:set_workspace(win.workspace)
        end
    end

    local function sync_mirror()
        local monitors = {}
        for _, mon in ipairs(hl.get_monitors({ all = true })) do
            if mon and mon.enabled ~= false and mon.name and not mon.name:match("^FALLBACK") then
                table.insert(monitors, mon)
            end
        end
        if #monitors == 0 then
            current_primary = nil
            return
        end

        local primary = nil
        for _, mon in ipairs(monitors) do
            if mon.name:match("^eDP") then
                primary = mon
                break
            end
        end
        primary = primary or monitors[1]

        local primary_changed = (primary.name ~= current_primary)
        if primary_changed or primary.is_mirror then
            hl.monitor({
                output = primary.name,
                mode = "preferred",
                position = "auto",
                scale = "auto",
                mirror = "",
            })
        end

        for _, mon in ipairs(monitors) do
            if mon.name ~= primary.name and (primary_changed or not mon.is_mirror) then
                hl.monitor({
                    output = mon.name,
                    mode = "preferred",
                    position = "auto",
                    scale = "auto",
                    mirror = primary.name,
                })
            end
        end

        current_primary = primary.name
        focus_greeter(primary)
    end

    local function schedule_sync()
        if sync_timer then
            sync_timer:set_enabled(false)
            sync_timer = nil
        end
        sync_timer = hl.timer(function()
            sync_timer = nil
            pcall(sync_mirror)
        end, { timeout = 150, type = "oneshot" })
    end

    hl.on("monitor.added", schedule_sync)
    hl.on("monitor.removed", schedule_sync)
    hl.on("hyprland.start", function()
        pcall(sync_mirror)
    end)
end)

dofile("/etc/greetd/hyprland-greeter-config.lua")
