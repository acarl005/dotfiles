# Fish completions for hyprctl (Hyprland 0.57.x)
# Built from hyprctl/src/main.cpp, hyprctl/src/hyprpaper/Hyprpaper.cpp,
# src/ipc/s1/Commands.cpp, and src/config/lua/bindings/LuaBindingsDispatchers.cpp.

# ---------------------------------------------------------------------------
# Core helpers
# ---------------------------------------------------------------------------

function __hyprctl_args
    set -l tokens (commandline -xpc)
    set -e tokens[1]
    set -l args
    set -l skip_next 0
    set -l end_opts 0

    for tok in $tokens
        if test $skip_next -eq 1
            set skip_next 0
            continue
        end
        if test $end_opts -eq 0
            switch $tok
                case --
                    set end_opts 1
                    continue
                case -i --instance
                    set skip_next 1
                    continue
                case '-*'
                    # Negative numbers (e.g. notify -1) are positional arguments, not flags
                    if not string match -rq '^-[0-9]' -- $tok
                        continue
                    end
            end
        end
        set -a args $tok
    end

    if test (count $args) -gt 0
        printf '%s\n' $args
    end
end

function __hyprctl_expecting_instance
    set -l tokens (commandline -xpc)
    test (count $tokens) -ge 2
    and string match -rq '^(-i|--instance)$' -- $tokens[-1]
end

function __hyprctl_needs_command
    if __hyprctl_expecting_instance
        return 1
    end
    set -l args (__hyprctl_args)
    test (count $args) -eq 0
end

# True when positional arg count equals $argv[1] and subcommand is in $argv[2..]
function __hyprctl_at_pos
    if __hyprctl_expecting_instance
        return 1
    end
    set -l pos $argv[1]
    set -l args (__hyprctl_args)
    test (count $args) -eq $pos
    and contains -- $args[1] $argv[2..]
end

# True when subcommand is $argv[1], positional arg count is $argv[2], and arg[2] is in $argv[3..]
function __hyprctl_subcmd_arg
    if __hyprctl_expecting_instance
        return 1
    end
    set -l cmd $argv[1]
    set -l pos $argv[2]
    set -l args (__hyprctl_args)
    test (count $args) -eq $pos
    and test "$args[1]" = "$cmd"
    and contains -- $args[2] $argv[3..]
end

function __hyprctl_using_command
    if __hyprctl_expecting_instance
        return 1
    end
    set -l args (__hyprctl_args)
    test (count $args) -ge 1
    and contains -- $args[1] $argv
end

# Run hyprctl forwarding -i/--instance if already specified on the command line
function __hyprctl_exec
    set -l tokens (commandline -xpc)
    set -l inst_args
    for idx in (seq 2 (count $tokens))
        if string match -rq '^(-i|--instance)$' -- $tokens[$idx]
            set -l next_idx (math $idx + 1)
            if test $next_idx -le (count $tokens)
                set inst_args -i $tokens[$next_idx]
            end
            break
        end
    end
    command hyprctl $inst_args $argv 2>/dev/null
end

# ---------------------------------------------------------------------------
# Dynamic state helpers
# ---------------------------------------------------------------------------

function __hyprctl_instances
    set -l raw (command hyprctl instances -j 2>/dev/null)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            to_entries[] |
            "\(.value.instance)\tPID \(.value.pid) (\(.value.wl_socket))",
            "\(.key)\t\(.value.instance) (PID \(.value.pid))"
        ' 2>/dev/null
    else
        printf '%s\n' $raw | string match -rg '"instance":\s*"([^"]+)"'
    end
end

function __hyprctl_monitors
    set -l raw (__hyprctl_exec -j monitors all)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            .[] | "\(.name)\t\((.description // "\(.width)x\(.height)") | gsub("[\t\r\n]+"; " "))"
        ' 2>/dev/null
    else
        printf '%s\n' $raw | string match -rg '"name":\s*"([^"]+)"'
    end
end

function __hyprctl_workspaces
    set -l raw (__hyprctl_exec -j workspaces)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            sort_by(.id // 999999, .name)[] |
            "\(.name)\tMonitor \(.monitor) (\(.windows) windows)"
        ' 2>/dev/null
    else
        printf '%s\n' $raw | string match -rg '"name":\s*"([^"]+)"'
    end
end

function __hyprctl_special_workspaces
    set -l raw (__hyprctl_exec -j workspaces)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            .[] | select(.name | startswith("special:")) |
            "\(.name | sub("^special:"; ""))\tSpecial workspace (\(.windows) windows)"
        ' 2>/dev/null
    end
end

function __hyprctl_submaps
    printf '%s\t%s\n' reset 'Return to default submap'
    set -l raw (__hyprctl_exec -j binds)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            [.[].submap | select(. != "" and . != "reset")] | unique[] |
            "\(.)\tSubmap"
        ' 2>/dev/null
    end
end

function __hyprctl_globalshortcuts
    set -l raw (__hyprctl_exec -j globalshortcuts)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            .[] | "\(.name)\t\((.description // "Global shortcut") | gsub("[\t\r\n]+"; " "))"
        ' 2>/dev/null
    end
end

function __hyprctl_keyboards
    printf '%s\t%s\n' \
        main 'Active main keyboard' \
        active 'Active main keyboard' \
        current 'Active main keyboard' \
        all 'All keyboards'

    set -l raw (__hyprctl_exec -j devices)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            .keyboards[]? | "\(.name)\t\((.active_keymap // .layout // "keyboard") | gsub("[\t\r\n]+"; " "))"
        ' 2>/dev/null
    end
end

function __hyprctl_xkb_layouts
    printf '%s\t%s\n' \
        next 'Switch to next layout' \
        prev 'Switch to previous layout'

    set -l args (__hyprctl_args)
    set -l kb $args[2]
    set -l raw (__hyprctl_exec -j devices)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r --arg kb "$kb" '
            (
                if ($kb == "main" or $kb == "active" or $kb == "current" or $kb == "all") then
                    (.keyboards[]? | select(.main == true)) // .keyboards[0]
                else
                    (.keyboards[]? | select(.name == $kb))
                end
            ) | .layout // "" | split(",") | to_entries[] | select(.value != "") |
            "\(.key)\tLayout \(.key): \(.value)"
        ' 2>/dev/null
    end
end

function __hyprctl_windows
    printf '%s\t%s\n' \
        active 'Currently focused window' \
        floating 'First floating window on active workspace' \
        tiled 'First tiled window on active workspace'

    set -l raw (__hyprctl_exec -j clients)
    or return
    if command -q jq
        printf '%s\n' $raw | jq -r '
            ([.[] | select(.class != "") | {c: .class, t: (.title | gsub("[\t\r\n]+"; " "))}] | unique_by(.c)[] |
                "class:\(.c)\t\(.t)"),
            (.[] |
                "address:\(.address)\t\((.class + ": " + .title) | gsub("[\t\r\n]+"; " "))",
                "pid:\(.pid)\t\((.class + ": " + .title) | gsub("[\t\r\n]+"; " "))")
        ' 2>/dev/null
    end
end

function __hyprctl_window_props
    printf '%s\t%s\n' \
        animation 'Animation style override' \
        max_size 'Maximum window size' \
        min_size 'Minimum window size' \
        opacity 'Active opacity' \
        opacity_inactive 'Inactive opacity' \
        opacity_fullscreen 'Fullscreen opacity' \
        opacity_override 'Whether active opacity is overridden' \
        opacity_inactive_override 'Whether inactive opacity is overridden' \
        opacity_fullscreen_override 'Whether fullscreen opacity is overridden' \
        active_border_color 'Active border color/gradient' \
        inactive_border_color 'Inactive border color/gradient' \
        allows_input 'Whether window accepts input' \
        decorate 'Draw window decorations' \
        focus_on_activate 'Focus window on activation request' \
        keep_aspect_ratio 'Keep aspect ratio when resizing' \
        nearest_neighbor 'Use nearest-neighbor scaling' \
        no_anim 'Disable animations' \
        no_blur 'Disable background blur' \
        no_dim 'Disable dimming' \
        no_focus 'Prevent window from receiving focus' \
        no_max_size 'Ignore maximum size hints' \
        no_shadow 'Disable drop shadow' \
        no_glow 'Disable inner glow' \
        no_wobble 'Disable wobble deformation' \
        no_shortcuts_inhibit 'Disallow shortcuts inhibitor' \
        opaque 'Force window opaque' \
        dim_around 'Dim everything around window' \
        force_rgbx 'Ignore alpha channel (RGBX)' \
        sync_fullscreen 'Sync fullscreen state with client' \
        immediate 'Allow tearing (immediate presentation)' \
        xray 'Xray blur mode' \
        render_unfocused 'Continue rendering when unfocused' \
        no_follow_mouse 'Ignore follow_mouse for this window' \
        no_screen_share 'Black out window in screen shares' \
        no_vrr 'Disable VRR for this window' \
        no_auto_hdr 'Disable automatic HDR' \
        persistent_size 'Remember floating window size' \
        stay_focused 'Keep focus on this window while open' \
        idle_inhibit 'Idle inhibit mode' \
        border_size 'Border size override' \
        rounding 'Corner rounding override' \
        rounding_power 'Corner rounding power override' \
        scroll_mouse 'Mouse scroll factor override' \
        scroll_touchpad 'Touchpad scroll factor override'
end

function __hyprctl_options
    set -l raw (__hyprctl_exec descriptions)
    or return
    if command -q jq
        set -l parsed (printf '%s\n' $raw | jq -r '
            .[] | "\(.name)\t\((.description // "") | gsub("[\t\r\n]+"; " "))"
        ' 2>/dev/null)
        if test $status -eq 0 -a (count $parsed) -gt 0
            printf '%s\n' $parsed
            return
        end
    end
    printf '%s\n' $raw | string match -rg '"name":\s*"([^"]+)"'
end

function __hyprctl_cursor_themes
    set -l data_home (set -q XDG_DATA_HOME; and echo $XDG_DATA_HOME; or echo ~/.local/share)
    set -l dirs "$data_home/icons" ~/.icons /usr/local/share/icons /usr/share/icons
    set -l themes
    for dir in $dirs
        test -d "$dir"; or continue
        for theme_dir in "$dir"/*
            if test -d "$theme_dir/cursors" -o -d "$theme_dir/hyprcursors"
                set -a themes (path basename -- "$theme_dir")
            end
        end
    end
    if test (count $themes) -gt 0
        printf '%s\n' $themes | sort -u
    end
end

function __hyprctl_hyprpaper_wallpaper
    set -l cur (commandline -ct)
    set -l parts (string split -- ',' $cur)
    set -l n (count $parts)

    if test $n -le 1
        printf ',\tAll / fallback monitors\n'
        for line in (__hyprctl_monitors)
            set -l mon (string split -m1 -- \t $line)
            if test (count $mon) -ge 2 -a -n "$mon[2]"
                printf '%s,\t%s\n' $mon[1] $mon[2]
            else
                printf '%s,\n' $mon[1]
            end
        end
    else if test $n -eq 2
        set -l prefix "$parts[1],"
        for p in (__fish_complete_path "$parts[2]")
            set -l kv (string split -m1 -- \t $p)
            if test (count $kv) -ge 2 -a -n "$kv[2]"
                printf '%s%s\t%s\n' $prefix $kv[1] $kv[2]
            else
                printf '%s%s\n' $prefix $kv[1]
            end
        end
    else if test $n -eq 3
        set -l prefix "$parts[1],$parts[2],"
        printf '%s%s\t%s\n' \
            $prefix cover 'Fill monitor, preserving aspect ratio (default)' \
            $prefix contain 'Fit inside monitor, preserving aspect ratio' \
            $prefix stretch 'Stretch to fill monitor' \
            $prefix fit 'Alias for stretch' \
            $prefix tile 'Tile wallpaper across monitor'
    end
end

# ---------------------------------------------------------------------------
# Lua dispatch & live VM introspection helpers
# ---------------------------------------------------------------------------

# Emit quoted Lua string candidates from "value\tdesc" lines
function __hyprctl_emit_lua_strings
    set -l pfx $argv[1]
    set -l q $argv[2]
    set -l suffix $argv[3]
    while read -l line
        test -n "$line"; or continue
        set -l kv (string split -m1 -- \t $line)
        set -l val (string replace -a -- '\\' '\\\\' $kv[1] | string replace -a -- $q "\\$q")
        if test (count $kv) -ge 2 -a -n "$kv[2]"
            printf '%s%s%s%s%s\t%s\n' $pfx $q $val $q $suffix $kv[2]
        else
            printf '%s%s%s%s%s\n' $pfx $q $val $q $suffix
        end
    end
end

function __hyprctl_unescape_cur
    set -l raw (commandline -ct)
    set -l unesc (string unescape -- $raw 2>/dev/null)
    if test $status -eq 0
        printf '%s' $unesc
    else
        string replace -r '^[\x27"]' '' -- $raw
    end
end

function __hyprctl_dispatch
    set -l args (__hyprctl_args)
    set -l prev_str ''
    if test (count $args) -gt 1
        set prev_str (string join ' ' -- $args[2..])
    end

    set -l raw (commandline -ct)
    set -l outer_q ''
    if string match -rq '^[\x27"]' -- $raw
        set outer_q (string sub -l 1 -- $raw)
    end
    set -l cur (__hyprctl_unescape_cur)

    set -l full $cur
    set -l strip_len 0
    if test -n "$prev_str"
        set full "$prev_str $cur"
        set strip_len (math (string length -- $prev_str) + 1)
    end

    # Stop once the dispatcher call is already closed
    if string match -rq '\)\s*$' -- $full
        return
    end

    # Pick a Lua string quote that won't collide with an outer double quote
    set -l def_q '"'
    if test "$outer_q" = '"'
        set def_q "'"
    end

    # 1. Table field VALUE completion: hl.dsp.<fn>({ ..., <key> = <quote?><partial>
    set -l m (string match -rg '^(hl\.dsp\.([a-z0-9_.]+)\(\{(?:.*,)?\s*([a-z0-9_]+)\s*=\s*)([\x27"]?)([^\x27"}\s,]*)$' -- $full)
    if test (count $m) -ge 4
        set -l pfx $m[1]
        if test $strip_len -gt 0
            set pfx (string sub -s (math $strip_len + 1) -- $pfx)
        end
        set -l fn $m[2]
        set -l key $m[3]
        set -l q $m[4]
        test -n "$q"; or set q $def_q

        switch $key
            case direction into_group into_or_create_group out_of_group
                printf '%s\t%s\n' \
                    left 'Move/focus left' \
                    right 'Move/focus right' \
                    up 'Move/focus up' \
                    down 'Move/focus down' | __hyprctl_emit_lua_strings $pfx $q ' })'
                if test "$key" = out_of_group
                    printf '%strue })\tRemove from group\n' $pfx
                end
            case action
                switch $fn
                    case window.fullscreen window.fullscreen_state
                        printf '%s\t%s\n' \
                            toggle 'Toggle fullscreen state' \
                            set 'Enable fullscreen state' \
                            unset 'Disable fullscreen state' | __hyprctl_emit_lua_strings $pfx $q ' })'
                    case '*'
                        printf '%s\t%s\n' \
                            toggle 'Toggle state' \
                            on 'Enable' \
                            off 'Disable' \
                            enable 'Enable' \
                            disable 'Disable' | __hyprctl_emit_lua_strings $pfx $q ' })'
                end
            case mode
                switch $fn
                    case window.fullscreen
                        printf '%s\t%s\n' \
                            fullscreen 'True fullscreen (covers bar)' \
                            maximized 'Maximized (keeps bar/gaps)' | __hyprctl_emit_lua_strings $pfx $q ' })'
                    case window.alter_zorder
                        printf '%s\t%s\n' \
                            top 'Move to top of stack' \
                            bottom 'Move to bottom of stack' | __hyprctl_emit_lua_strings $pfx $q ' })'
                end
            case state
                printf '%s\t%s\n' \
                    down 'Key press' \
                    up 'Key release' \
                    repeat 'Key repeat' | __hyprctl_emit_lua_strings $pfx $q ' })'
            case monitor monitor1 monitor2
                __hyprctl_monitors | __hyprctl_emit_lua_strings $pfx $q ' })'
            case workspace
                begin
                    __hyprctl_workspaces
                    printf '%s\t%s\n' \
                        'e+1' 'Next existing workspace' \
                        'e-1' 'Previous existing workspace' \
                        '+1' 'Next workspace ID' \
                        '-1' 'Previous workspace ID' \
                        empty 'First empty workspace' \
                        previous 'Previously focused workspace'
                end | __hyprctl_emit_lua_strings $pfx $q ' })'
            case window target with other
                __hyprctl_windows | __hyprctl_emit_lua_strings $pfx $q ' })'
            case prop
                __hyprctl_window_props | __hyprctl_emit_lua_strings $pfx $q ', value='
            case follow relative group_aware layout_aware all forward next prev tiled floating keep_aspect_ratio urgent_or_last last on_current_monitor
                printf '%strue })\tBoolean true\n%sfalse })\tBoolean false\n' $pfx $pfx
        end
        return
    end

    # 2. Table field KEY completion: hl.dsp.<fn>({ ... <partial_key>
    set -l km (string match -rg '^(hl\.dsp\.([a-z0-9_.]+)\(\{(?:.*,)?\s*)([a-z0-9_]*)$' -- $full)
    if test (count $km) -ge 2
        set -l pfx $km[1]
        if test $strip_len -gt 0
            set pfx (string sub -s (math $strip_len + 1) -- $pfx)
        end
        set -l fn $km[2]

        switch $fn
            case focus
                printf '%s%s\t%s\n' \
                    $pfx 'direction=' 'Focus window in direction (left/right/up/down)' \
                    $pfx 'workspace=' 'Switch to workspace' \
                    $pfx 'monitor=' 'Focus monitor' \
                    $pfx 'window=' 'Focus window by selector' \
                    $pfx 'on_current_monitor=' 'Focus workspace on current monitor (bool)' \
                    $pfx 'urgent_or_last=true })' 'Focus urgent or last window' \
                    $pfx 'last=true })' 'Focus current or last window'
            case dpms
                printf '%s%s\t%s\n' \
                    $pfx 'action=' 'toggle / on / off' \
                    $pfx 'monitor=' 'Target monitor (optional)'
            case pass
                printf '%s%s\t%s\n' $pfx 'window=' 'Target window selector'
            case send_shortcut
                printf '%s%s\t%s\n' \
                    $pfx 'mods=' 'Modifier keys (e.g. "CTRL")' \
                    $pfx 'key=' 'Key name (e.g. "c")' \
                    $pfx 'window=' 'Target window selector (optional)'
            case send_key_state
                printf '%s%s\t%s\n' \
                    $pfx 'mods=' 'Modifier keys' \
                    $pfx 'key=' 'Key name' \
                    $pfx 'state=' 'down / up / repeat' \
                    $pfx 'window=' 'Target window selector (optional)'
            case cursor.move
                printf '%s%s\t%s\n' \
                    $pfx 'x=' 'X coordinate' \
                    $pfx 'y=' 'Y coordinate'
            case cursor.move_to_corner
                printf '%s%s\t%s\n' \
                    $pfx 'corner=' '0=BL, 1=BR, 2=TR, 3=TL' \
                    $pfx 'window=' 'Target window selector (optional)'
            case group.toggle group.next group.prev window.close window.kill window.center window.clear_tags
                printf '%s%s\t%s\n' $pfx 'window=' 'Target window selector (optional)'
            case group.active
                printf '%s%s\t%s\n' \
                    $pfx 'index=' '1-based tab index' \
                    $pfx 'window=' 'Target window selector (optional)'
            case group.move_window
                printf '%s%s\t%s\n' $pfx 'forward=' 'Move forward in group (bool)'
            case group.lock
                printf '%s%s\t%s\n' \
                    $pfx 'action=' 'toggle / on / off' \
                    $pfx 'all=' 'Lock all groups globally (bool)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.signal
                printf '%s%s\t%s\n' \
                    $pfx 'signal=' 'POSIX signal number (e.g. 9, 15)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.float window.pseudo window.pin
                printf '%s%s\t%s\n' \
                    $pfx 'action=' 'toggle / on / off' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.deny_from_group
                printf '%s%s\t%s\n' $pfx 'action=' 'toggle / on / off'
            case window.fullscreen
                printf '%s%s\t%s\n' \
                    $pfx 'mode=' 'fullscreen / maximized' \
                    $pfx 'action=' 'toggle / set / unset' \
                    $pfx 'layout_aware=' 'Respect layout fullscreen (bool)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.fullscreen_state
                printf '%s%s\t%s\n' \
                    $pfx 'internal=' 'Internal mode (0=none, 1=max, 2=fs, 3=both)' \
                    $pfx 'client=' 'Client mode (0=none, 1=max, 2=fs, 3=both)' \
                    $pfx 'action=' 'set / toggle / unset' \
                    $pfx 'layout_aware=' 'Respect layout fullscreen (bool)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.move
                printf '%s%s\t%s\n' \
                    $pfx 'direction=' 'Move in direction (left/right/up/down)' \
                    $pfx 'workspace=' 'Move to workspace' \
                    $pfx 'monitor=' 'Move to monitor' \
                    $pfx 'follow=' 'Follow window to destination (bool)' \
                    $pfx 'x=' 'Target X position' \
                    $pfx 'y=' 'Target Y position' \
                    $pfx 'relative=' 'Relative x/y offset (bool)' \
                    $pfx 'group_aware=' 'Move window or group (bool)' \
                    $pfx 'into_group=' 'Move into group in direction' \
                    $pfx 'into_or_create_group=' 'Move into or create group in direction' \
                    $pfx 'out_of_group=' 'Move out of group (bool or direction)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.swap
                printf '%s%s\t%s\n' \
                    $pfx 'direction=' 'Swap in direction (left/right/up/down)' \
                    $pfx 'target=' 'Target window selector' \
                    $pfx 'next=true })' 'Swap with next window' \
                    $pfx 'prev=true })' 'Swap with previous window' \
                    $pfx 'window=' 'Source window selector (optional)'
            case window.cycle_next
                printf '%s%s\t%s\n' \
                    $pfx 'next=' 'Cycle forward (bool)' \
                    $pfx 'tiled=' 'Only tiled windows (bool)' \
                    $pfx 'floating=' 'Only floating windows (bool)' \
                    $pfx 'window=' 'Reference window selector (optional)'
            case window.tag
                printf '%s%s\t%s\n' \
                    $pfx 'tag=' 'Tag name (prefix +/- to add/remove)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.alter_zorder
                printf '%s%s\t%s\n' \
                    $pfx 'mode=' 'top / bottom' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.set_prop
                printf '%s%s\t%s\n' \
                    $pfx 'prop=' 'Window property name' \
                    $pfx 'value=' 'Property value' \
                    $pfx 'window=' 'Target window selector (optional)'
            case window.resize
                printf '%s%s\t%s\n' \
                    $pfx 'x=' 'Target width (or delta if relative)' \
                    $pfx 'y=' 'Target height (or delta if relative)' \
                    $pfx 'relative=' 'Relative delta (bool)' \
                    $pfx 'keep_aspect_ratio=' 'Mouse resize aspect ratio (bool)' \
                    $pfx 'window=' 'Target window selector (optional)'
            case workspace.rename
                printf '%s%s\t%s\n' \
                    $pfx 'workspace=' 'Target workspace selector' \
                    $pfx 'name=' 'New workspace name (omit to clear)'
            case workspace.change_id
                printf '%s%s\t%s\n' \
                    $pfx 'workspace=' 'Target workspace selector' \
                    $pfx 'id=' 'New numeric workspace ID'
            case workspace.move
                printf '%s%s\t%s\n' \
                    $pfx 'monitor=' 'Destination monitor selector' \
                    $pfx 'workspace=' 'Workspace selector (default: active)'
            case workspace.show
                printf '%s%s\t%s\n' $pfx 'workspace=' 'Workspace selector'
            case workspace.swap_monitors
                printf '%s%s\t%s\n' \
                    $pfx 'monitor1=' 'First monitor selector' \
                    $pfx 'monitor2=' 'Second monitor selector'
        end
        return
    end

    # 3. Single-string argument completion for non-table dispatchers
    set -l sm (string match -rg '^(hl\.dsp\.(submap|workspace\.toggle_special|global)\(\s*)([\x27"]?)([^\x27") ]*)$' -- $full)
    if test (count $sm) -ge 2
        set -l pfx $sm[1]
        if test $strip_len -gt 0
            set pfx (string sub -s (math $strip_len + 1) -- $pfx)
        end
        set -l fn $sm[2]
        set -l q $sm[3]
        test -n "$q"; or set q $def_q

        switch $fn
            case submap
                __hyprctl_submaps | __hyprctl_emit_lua_strings $pfx $q ')'
            case workspace.toggle_special
                __hyprctl_special_workspaces | __hyprctl_emit_lua_strings $pfx $q ')'
            case global
                __hyprctl_globalshortcuts | __hyprctl_emit_lua_strings $pfx $q ')'
        end
        return
    end

    # Only offer the top-level dispatcher catalog on the first token of dispatch
    if test -n "$prev_str"
        return
    end

    # 4. Top-level dispatcher catalog (all 52 active hl.dsp.* dispatchers)
    printf '%s\t%s\n' \
        'hl.dsp.dpms({' 'Control DPMS: ({ action?, monitor? })' \
        'hl.dsp.event(' 'Emit custom IPC event: ("data")' \
        'hl.dsp.exec_cmd(' 'Run command: ("cmd", rules?)' \
        'hl.dsp.exec_raw(' 'Run raw command without rules: ("cmd")' \
        'hl.dsp.exit()' 'Exit Hyprland' \
        'hl.dsp.focus({' 'Focus direction/workspace/monitor/window/last' \
        'hl.dsp.force_idle(' 'Force idle timeout: (seconds)' \
        'hl.dsp.force_renderer_reload()' 'Force renderer reload' \
        'hl.dsp.global(' 'Trigger global shortcut: ("name", activate?)' \
        'hl.dsp.layout(' 'Send layout message: ("msg")' \
        'hl.dsp.no_op()' 'Do nothing' \
        'hl.dsp.pass({' 'Pass keybind to window: ({ window })' \
        'hl.dsp.release_input_capture()' 'Release active input capture' \
        'hl.dsp.reload_config()' 'Reload Hyprland configuration' \
        'hl.dsp.send_key_state({' 'Send key state: ({ mods, key, state, window? })' \
        'hl.dsp.send_shortcut({' 'Send shortcut: ({ mods, key, window? })' \
        'hl.dsp.submap(' 'Switch keybind submap: ("name")' \
        'hl.dsp.cursor.move({' 'Move cursor: ({ x, y })' \
        'hl.dsp.cursor.move_to_corner({' 'Move cursor to corner: ({ corner, window? })' \
        'hl.dsp.group.active({' 'Focus group window by index: ({ index, window? })' \
        'hl.dsp.group.lock()' 'Toggle group lock (or ({ action?, all?, window? }))' \
        'hl.dsp.group.move_window({' 'Reorder window in group: ({ forward? })' \
        'hl.dsp.group.next()' 'Focus next window in group (or ({ window }))' \
        'hl.dsp.group.prev()' 'Focus previous window in group (or ({ window }))' \
        'hl.dsp.group.toggle()' 'Toggle window group (or ({ window }))' \
        'hl.dsp.window.alter_zorder({' 'Alter z-order: ({ mode, window? })' \
        'hl.dsp.window.bring_to_top()' 'Bring active window to top' \
        'hl.dsp.window.center()' 'Center floating window (or ({ window }))' \
        'hl.dsp.window.clear_tags()' 'Clear window tags (or ({ window }))' \
        'hl.dsp.window.close()' 'Close window (or ({ window }))' \
        'hl.dsp.window.cycle_next({' 'Cycle focus: ({ next?, tiled?, floating?, window? })' \
        'hl.dsp.window.deny_from_group()' 'Deny window from group (or ({ action? }))' \
        'hl.dsp.window.drag()' 'Start interactive mouse drag' \
        'hl.dsp.window.float({' 'Float window: ({ action?, window? })' \
        'hl.dsp.window.fullscreen({' 'Fullscreen window: ({ mode?, action?, layout_aware?, window? })' \
        'hl.dsp.window.fullscreen_state({' 'Set internal/client fullscreen: ({ internal, client, action?, layout_aware?, window? })' \
        'hl.dsp.window.kill()' 'Kill window process (or ({ window }))' \
        'hl.dsp.window.move({' 'Move window: ({ direction|workspace|monitor|x,y|into_group|out_of_group })' \
        'hl.dsp.window.pin()' 'Pin floating window (or ({ action?, window? }))' \
        'hl.dsp.window.pseudo()' 'Toggle pseudotile (or ({ action?, window? }))' \
        'hl.dsp.window.resize({' 'Resize window: ({ x, y, relative?, window? } | { keep_aspect_ratio })' \
        'hl.dsp.window.set_prop({' 'Set window property: ({ prop, value, window? })' \
        'hl.dsp.window.signal({' 'Send POSIX signal: ({ signal, window? })' \
        'hl.dsp.window.swap({' 'Swap window: ({ direction|target|next|prev, window? })' \
        'hl.dsp.window.tag({' 'Tag window: ({ tag, window? })' \
        'hl.dsp.window.toggle_swallow()' 'Toggle window swallowing' \
        'hl.dsp.workspace.change_id({' 'Change workspace ID: ({ workspace, id })' \
        'hl.dsp.workspace.move({' 'Move workspace to monitor: ({ monitor, workspace? })' \
        'hl.dsp.workspace.rename({' 'Rename workspace: ({ workspace, name? })' \
        'hl.dsp.workspace.show({' 'Show workspace: ({ workspace })' \
        'hl.dsp.workspace.swap_monitors({' 'Swap active workspaces: ({ monitor1, monitor2 })' \
        'hl.dsp.workspace.toggle_special(' 'Toggle special workspace: ("name"?)'
end

# Side-effect-free live Lua VM introspection for eval / repl via `hyprctl repl`.
# Only walks pure rawget() chains from _G; never evaluates user function calls.
function __hyprctl_lua_eval
    set -l args (__hyprctl_args)
    set -l prev_str ''
    if test (count $args) -gt 1
        set prev_str (string join ' ' -- $args[2..])
    end

    set -l cur (__hyprctl_unescape_cur)
    set -l chain (string match -r '[A-Za-z_][A-Za-z0-9_.]*$' -- $cur)
    set -l lead (string replace -r '[A-Za-z_][A-Za-z0-9_.]*$' '' -- $cur)

    set -l parent_path ''
    set -l emit_pfx $lead
    if string match -q '*.*' -- $chain
        set parent_path (string replace -r '\.[^.]*$' '' -- $chain)
        set emit_pfx "$lead$parent_path."
    else if test -n "$prev_str" -a -z "$lead"
        # Continue a dotted chain split across spaces (e.g. `hyprctl repl hl. plugin. <Tab>`)
        set -l prev_chain (string match -r '[A-Za-z_][A-Za-z0-9_]*(?:\s*\.\s*[A-Za-z_][A-Za-z0-9_]*)*\s*\.\s*$' -- $prev_str)
        if test -n "$prev_chain"
            set parent_path (string replace -ra '\s+' '' -- $prev_chain | string replace -r '\.$' '')
            set emit_pfx ''
        end
    end

    # Strictly validate parent_path before passing into Lua
    if test -n "$parent_path"
        if not string match -rq '^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$' -- $parent_path
            return
        end
    end

    set -l lua_code "local t=_G; for s in string.gmatch(\"$parent_path\", \"[^.]+\") do if type(t)~=\"table\" then t=nil break end t=rawget(t,s) end if type(t)==\"table\" then for k,v in pairs(t) do if type(k)==\"string\" and k:match(\"^[A-Za-z_][A-Za-z0-9_]*\$\") and k~=\"_G\" and k~=\"_VERSION\" then local tv=type(v) if tv==\"table\" then print(k..\".\\ttable\") elseif tv==\"function\" then print(k..\"(\\tfunction\") else print(k..\"\\t\"..tv) end end end end"

    for line in (__hyprctl_exec repl "$lua_code")
        # Skip error responses if Hyprland isn't running or Lua config isn't active
        string match -q 'error:*' -- $line; and return
        string match -q 'eval is only supported*' -- $line; and return
        set -l kv (string split -m1 -- \t $line)
        if test (count $kv) -ge 2
            printf '%s%s\t%s\n' $emit_pfx $kv[1] $kv[2]
        end
    end
end

# ---------------------------------------------------------------------------
# Disable default filename completion
# ---------------------------------------------------------------------------
complete -c hyprctl -f

# ---------------------------------------------------------------------------
# Global & command-scoped flags (from hyprctl/src/main.cpp)
# ---------------------------------------------------------------------------
complete -c hyprctl -s j -d 'Output in JSON'
complete -c hyprctl -s r -d 'Refresh state after issuing command'
complete -c hyprctl -s q -l quiet -d 'Disable output of hyprctl'
complete -c hyprctl -s i -l instance -x -a '(__hyprctl_instances)' -d 'Target specific Hyprland instance'
complete -c hyprctl -n __hyprctl_needs_command -l batch -d 'Execute ";"-separated batch of commands'

# Command-specific flags (accepted before or after their subcommand)
complete -c hyprctl -n '__hyprctl_needs_command; or __hyprctl_using_command clients' \
    -s a -d 'Include unmapped windows (clients)'
complete -c hyprctl -n '__hyprctl_needs_command; or __hyprctl_using_command systeminfo' \
    -s c -l config -d 'Include Hyprland config in output (systeminfo)'
complete -c hyprctl -n '__hyprctl_needs_command; or __hyprctl_using_command rollinglog' \
    -s f -l follow -d 'Follow log output continuously (rollinglog)'

# --help (global + commands with dedicated help text in main.cpp)
complete -c hyprctl -n '__hyprctl_needs_command; or __hyprctl_using_command hyprpaper hyprsunset notify output plugin getprop switchxkblayout' \
    -l help -d 'Show help message'

# ---------------------------------------------------------------------------
# Top-level commands (from src/ipc/s1/Commands.cpp + hyprctl/src/main.cpp)
# ---------------------------------------------------------------------------
complete -c hyprctl -n __hyprctl_needs_command -a activewindow -d 'Get active window name and properties'
complete -c hyprctl -n __hyprctl_needs_command -a activeworkspace -d 'Get active workspace and properties'
complete -c hyprctl -n __hyprctl_needs_command -a animations -d 'List configured animations and beziers'
complete -c hyprctl -n __hyprctl_needs_command -a binds -d 'List all registered binds'
complete -c hyprctl -n __hyprctl_needs_command -a clients -d 'List all windows and their properties'
complete -c hyprctl -n __hyprctl_needs_command -a configerrors -d 'List current config parsing errors'
complete -c hyprctl -n __hyprctl_needs_command -a cursorpos -d 'Get cursor position in global coordinates'
complete -c hyprctl -n __hyprctl_needs_command -a decorations -d 'List decorations for a window'
complete -c hyprctl -n __hyprctl_needs_command -a deprecated-config -d 'List deprecated config option notices'
complete -c hyprctl -n __hyprctl_needs_command -a descriptions -d 'Dump all config options and descriptions as JSON'
complete -c hyprctl -n __hyprctl_needs_command -a devices -d 'List connected input devices'
complete -c hyprctl -n __hyprctl_needs_command -a dismissnotify -d 'Dismiss all or up to AMOUNT notifications'
complete -c hyprctl -n __hyprctl_needs_command -a dispatch -d 'Invoke a Lua dispatcher via hl.dispatch(...)'
complete -c hyprctl -n __hyprctl_needs_command -a eval -d 'Execute a Lua string'
complete -c hyprctl -n __hyprctl_needs_command -a getoption -d 'Get a config option value'
complete -c hyprctl -n __hyprctl_needs_command -a getprop -d 'Get a window property'
complete -c hyprctl -n __hyprctl_needs_command -a globalshortcuts -d 'List all global shortcuts and hotkeys'
complete -c hyprctl -n __hyprctl_needs_command -a hyprpaper -d 'Issue a hyprpaper request'
complete -c hyprctl -n __hyprctl_needs_command -a hyprsunset -d 'Issue a hyprsunset request'
complete -c hyprctl -n __hyprctl_needs_command -a instances -d 'List all running Hyprland instances'
complete -c hyprctl -n __hyprctl_needs_command -a kill -d 'Enter click-to-kill mode (ESC to exit)'
complete -c hyprctl -n __hyprctl_needs_command -a layers -d 'List all surface layers'
complete -c hyprctl -n __hyprctl_needs_command -a locked -d 'Check whether the session is locked'
complete -c hyprctl -n __hyprctl_needs_command -a monitors -d 'List active outputs ("monitors all" for all)'
complete -c hyprctl -n __hyprctl_needs_command -a notify -d 'Send a Hyprland notification'
complete -c hyprctl -n __hyprctl_needs_command -a output -d 'Add or remove virtual outputs'
complete -c hyprctl -n __hyprctl_needs_command -a plugin -d 'Load, unload, or list plugins'
complete -c hyprctl -n __hyprctl_needs_command -a reload -d 'Reload Hyprland configuration'
complete -c hyprctl -n __hyprctl_needs_command -a reloadshaders -d 'Reload Hyprland shaders'
complete -c hyprctl -n __hyprctl_needs_command -a repl -d 'Enter interactive Lua REPL or evaluate Lua code'
complete -c hyprctl -n __hyprctl_needs_command -a rollinglog -d 'Print tail of the log (supports -f/--follow)'
complete -c hyprctl -n __hyprctl_needs_command -a setcursor -d 'Set cursor theme and size'
complete -c hyprctl -n __hyprctl_needs_command -a seterror -d 'Set or disable the Hyprland error overlay'
complete -c hyprctl -n __hyprctl_needs_command -a splash -d 'Get the current splash message'
complete -c hyprctl -n __hyprctl_needs_command -a status -d 'Get internal status information'
complete -c hyprctl -n __hyprctl_needs_command -a submap -d 'Get the current keybind submap'
complete -c hyprctl -n __hyprctl_needs_command -a switchxkblayout -d 'Switch XKB layout for a keyboard'
complete -c hyprctl -n __hyprctl_needs_command -a systeminfo -d 'Get system info (supports -c/--config)'
complete -c hyprctl -n __hyprctl_needs_command -a version -d 'Print Hyprland version, flags, commit, and branch'
complete -c hyprctl -n __hyprctl_needs_command -a workspacerules -d 'List all workspace rules'
complete -c hyprctl -n __hyprctl_needs_command -a workspaces -d 'List all workspaces and their properties'

# ---------------------------------------------------------------------------
# Subcommand argument completions
# ---------------------------------------------------------------------------

# dispatch <lua_dispatcher>
complete -c hyprctl -n '__hyprctl_using_command dispatch' -a '(__hyprctl_dispatch)'

# eval <lua_code> / repl [lua_code]
complete -c hyprctl -n '__hyprctl_using_command eval repl' -a '(__hyprctl_lua_eval)'

# monitors [all]
complete -c hyprctl -n '__hyprctl_at_pos 1 monitors' -a all -d 'Include disabled outputs'

# reload [full-reset]
complete -c hyprctl -n '__hyprctl_at_pos 1 reload' -a full-reset -d 'Reset config manager and caches completely'

# getoption <option>
complete -c hyprctl -n '__hyprctl_at_pos 1 getoption' -a '(__hyprctl_options)'

# decorations <window_selector>
complete -c hyprctl -n '__hyprctl_at_pos 1 decorations' -a '(__hyprctl_windows)'

# getprop <window_selector> <property>
complete -c hyprctl -n '__hyprctl_at_pos 1 getprop' -a '(__hyprctl_windows)'
complete -c hyprctl -n '__hyprctl_at_pos 2 getprop' -a '(__hyprctl_window_props)'

# seterror <color|disable> [message...]
complete -c hyprctl -n '__hyprctl_at_pos 1 seterror' -a disable -d 'Clear the Hyprland error overlay'

# setcursor <theme> <size>
complete -c hyprctl -n '__hyprctl_at_pos 1 setcursor' -a '(__hyprctl_cursor_themes)' -d 'Cursor theme'
complete -c hyprctl -n '__hyprctl_at_pos 2 setcursor' -a '16 24 32 48 64' -d 'Cursor size (px)'

# notify <icon> <time_ms> <color> [fontsize:<n>] <message...>
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 0 -d 'Warning icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 1 -d 'Info icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 2 -d 'Hint icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 3 -d 'Error icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 4 -d 'Confused icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 5 -d 'Ok icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a 6 -d 'No icon'
complete -c hyprctl -n '__hyprctl_at_pos 1 notify' -a -1 -d 'No icon'
complete -c hyprctl -n '__hyprctl_at_pos 3 notify' -a 0 -d 'Default color for icon'

# output <create|add <backend> [name] | remove|destroy <name>>
complete -c hyprctl -n '__hyprctl_at_pos 1 output' -a create -d 'Create a virtual output'
complete -c hyprctl -n '__hyprctl_at_pos 1 output' -a add -d 'Alias for create'
complete -c hyprctl -n '__hyprctl_at_pos 1 output' -a remove -d 'Remove a virtual output'
complete -c hyprctl -n '__hyprctl_at_pos 1 output' -a destroy -d 'Alias for remove'

complete -c hyprctl -n '__hyprctl_subcmd_arg output 2 create add' -a auto -d 'Auto-select backend'
complete -c hyprctl -n '__hyprctl_subcmd_arg output 2 create add' -a headless -d 'Headless backend'
complete -c hyprctl -n '__hyprctl_subcmd_arg output 2 create add' -a wayland -d 'Wayland backend'
complete -c hyprctl -n '__hyprctl_subcmd_arg output 2 remove destroy' -a '(__hyprctl_monitors)'

# plugin <load <path> | unload <path> | list>
complete -c hyprctl -n '__hyprctl_at_pos 1 plugin' -a load -d 'Load a plugin (.so absolute path)'
complete -c hyprctl -n '__hyprctl_at_pos 1 plugin' -a unload -d 'Unload a loaded plugin (.so path)'
complete -c hyprctl -n '__hyprctl_at_pos 1 plugin' -a list -d 'List loaded plugins'
complete -c hyprctl -n '__hyprctl_subcmd_arg plugin 2 load unload' -a '(__fish_complete_suffix .so)'

# switchxkblayout <device> <next|prev|id>
complete -c hyprctl -n '__hyprctl_at_pos 1 switchxkblayout' -a '(__hyprctl_keyboards)'
complete -c hyprctl -n '__hyprctl_at_pos 2 switchxkblayout' -a '(__hyprctl_xkb_layouts)'

# hyprpaper <wallpaper|listactive>
complete -c hyprctl -n '__hyprctl_at_pos 1 hyprpaper' -a wallpaper -d 'Set wallpaper: [mon],[path],[fit_mode]'
complete -c hyprctl -n '__hyprctl_at_pos 1 hyprpaper' -a listactive -d 'List active wallpapers'
complete -c hyprctl -n '__hyprctl_subcmd_arg hyprpaper 2 wallpaper' -a '(__hyprctl_hyprpaper_wallpaper)'

# hyprsunset <temperature|identity|gamma>
complete -c hyprctl -n '__hyprctl_at_pos 1 hyprsunset' -a temperature -d 'Set blue-light filter temperature (K)'
complete -c hyprctl -n '__hyprctl_at_pos 1 hyprsunset' -a identity -d 'Disable blue-light filter'
complete -c hyprctl -n '__hyprctl_at_pos 1 hyprsunset' -a gamma -d 'Set gamma percentage'
