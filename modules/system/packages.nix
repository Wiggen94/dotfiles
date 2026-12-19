# System packages + custom writeShellScriptBin tools (incl. nrs)
{
  config,
  pkgs,
  lib,
  inputs,
  hostName,
  ...
}:
let
  isWorkHost = hostName == "sikt";
  # Per-host desktop config (monitors, effect tuning) — shared with the Home
  # Manager side so the scripts below don't re-hardcode values that live in
  # hostConfig.
  hostCommon = import ../home/_common.nix { inherit lib hostName; };
  hostTuning = hostCommon.currentHost.tuning;
  hostPrimaryOutput = hostCommon.currentHost.primaryOutput;
  hostDimInactive = if hostCommon.currentHost.dimInactive then "true" else "false";
  # Internal-panel gaps rule (m[eDP-1]) lives in modules/home/_common.nix and
  # overrides general.gaps_* for that monitor. gaming-mode-toggle's global
  # zeros never reach it, so laptop hosts kept their 3/6 gaps plus border in
  # gaming mode. Restates the same zeros as a workspace rule on the same
  # selector, which does win.
  hostInternalPanel = hostCommon.currentHost.internalPanel;
  # omarchy's bar toggle. The script is HOME-MANAGER-owned
  # (~/.local/share/omarchy/bin/omarchy-toggle-bar), not in systemPackages, so
  # a system-level script must spell out the absolute path. `omarchy-toggle
  # bar-off on` then `omarchy-shell -q omarchy.bar syncHidden`.
  #
  # What this replaced: `hl.dsp.global("quickshell:bartoggle")`, which returns
  # "ok" for an unknown target but toggles nothing — that global is never
  # registered (hyprctl globalshortcuts lists omarchy:menu.*, omarchy:panel.*
  # and omarchy:audio.*, no bar entry). So gaming mode never hid the bar at
  # all, and its "restore if it was visible" branch was dead code too.
  # $HOME at runtime, not the Nix-side home path: gaming-mode-toggle is always
  # run by the logged-in user (Super+G → hyprctl dispatch), and referring to
  # config.home-manager from a NixOS module can recurse through the HM module.
  omarchyToggleBar = ''"$HOME/.local/share/omarchy/bin/omarchy-toggle-bar"'';
  # Extracts the embedded icon from AppImages for Nautilus thumbnails.
  # AppImages are an ELF runtime with a squashfs appended — the superblock
  # offset varies per build, so scan for the first valid one.
  appimage-thumbnailer = pkgs.writeShellScriptBin "appimage-thumbnailer" ''
    export PATH="${lib.makeBinPath [
      pkgs.squashfs-tools
      pkgs.imagemagick
      pkgs.gnugrep
      pkgs.findutils
      pkgs.coreutils
    ]}:$PATH"
    input="$1"; output="$2"; size="$3"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    off=""
    while IFS=: read -r pos _; do
      if unsquashfs -s -o "$pos" "$input" >/dev/null 2>&1; then off="$pos"; break; fi
    done < <(grep -abo 'hsqs' "$input")
    [ -n "$off" ] || exit 1

    # .DirIcon is a symlink to the embedded icon (-follow resolves chains)
    unsquashfs -quiet -follow -o "$off" -dest "$tmp" "$input" .DirIcon 2>/dev/null
    icon="$tmp/.DirIcon"
    if [ ! -f "$icon" ]; then
      # tauri-built AppImages can point .DirIcon at an absolute build-machine
      # path that's absent from the archive — fall back to any hicolor icon
      unsquashfs -quiet -o "$off" -dest "$tmp" "$input" 'usr/share/icons/hicolor/*/apps/*' 2>/dev/null
      icon="$(find "$tmp" -path '*hicolor*apps*' -type f \( -name '*.png' -o -name '*.svg' \) -printf '%s %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)"
    fi
    [ -n "$icon" ] || exit 1
    magick "$icon" -thumbnail "''${size}x''${size}" "$output" 2>/dev/null
  '';

in
{

  environment.systemPackages = [
    # ═══════════════════════════════════════════════════════════════════════════
    # X11 FORWARDING
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.xauth # Required for SSH X11 forwarding
    pkgs.setxkbmap # Set XWayland keymap at session start (XWayland ignores Hyprland's wl keymap)

    # ═══════════════════════════════════════════════════════════════════════════
    # MODERN CLI TOOLS - Rust-powered replacements for classic Unix utilities
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.eza # ls replacement with icons, git integration
    pkgs.bat # cat replacement with syntax highlighting
    pkgs.charm-freeze # render terminal output/commands to PNG (used by `shot`)
    pkgs.glow # Terminal markdown renderer
    pkgs.fd # find replacement, faster and more intuitive
    pkgs.ripgrep # grep replacement, blazingly fast
    pkgs.dust # du replacement, visual disk usage
    pkgs.duf # df replacement, modern disk usage
    pkgs.procs # ps replacement, better process viewer
    pkgs.sd # sed replacement, simpler syntax
    pkgs.choose # cut/awk replacement, human-friendly field selection
    pkgs.hyperfine # Command benchmarking tool
    pkgs.tokei # Code statistics (lines of code by language)
    pkgs.powertop # Power consumption analyzer (useful on laptops)
    pkgs.vulkan-tools # Vulkan utilities (vulkaninfo) — all GPUs
    pkgs.mesa-demos # OpenGL info (glxinfo, glxgears) — all GPUs
    pkgs.libva-utils # VA-API info (vainfo) — all GPUs
    pkgs.gping # ping with graph visualization
    pkgs.doggo # dig replacement, modern DNS client
    pkgs.hexyl # Modern hex viewer
    pkgs.delta # Better git diff viewer
    pkgs.zoxide # Smart cd that learns your habits
    pkgs.atuin # Shell history with sync and fuzzy search
    pkgs.direnv # Per-directory environment variables
    pkgs.nix-direnv # Direnv integration for Nix
    pkgs.yazi # Terminal file manager (blazingly fast)
    pkgs.tealdeer # tldr pages - simplified man pages
    pkgs.navi # Interactive cheatsheet tool
    pkgs.fzf # Fuzzy finder

    # ═══════════════════════════════════════════════════════════════════════════
    # SYSTEM INFORMATION & MONITORING
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.fastfetch # System info like neofetch but faster
    pkgs.htop # Interactive process viewer
    pkgs.btop # System monitor with Catppuccin theme
    pkgs.nvtopPackages.full # NVIDIA GPU monitor
    pkgs.lm_sensors # Hardware sensors (run 'sensors' command)
    pkgs.bandwhich # Network utilization by process
    pkgs.lsof # List open files
    pkgs.psmisc # killall/fuser

    # ═══════════════════════════════════════════════════════════════════════════
    # GIT TOOLS
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.git
    pkgs.lazygit # Terminal UI for git
    pkgs.gh # GitHub CLI
    pkgs.glab # GitLab CLI
    pkgs.git-crypt # Encrypt files in git repos

    # ═══════════════════════════════════════════════════════════════════════════
    # SSH AGENT (1Password stays the key vault; native ssh-agent handles runtime)
    # ═══════════════════════════════════════════════════════════════════════════
    # 1Password's own SSH agent (~/.1password/agent.sock) locks unpredictably
    # and the Linux app exposes no "auto-lock minutes" control to loosen it
    # (checked directly in-app, 2026-09-09). `op signin` shares 1Password's
    # unlock state though (developers.cliSharedLockState.enabled, already on
    # in ~/.config/1Password/settings/settings.json) — confirmed working
    # end-to-end. So: sign in once per session via `op`, pull every SSH Key
    # item's private key out, and hand them to the native ssh-agent
    # (programs.ssh.startAgent, modules/system/users.nix) instead. From then
    # on SSH/git push never touch 1Password's own lock timer again — the
    # native agent (and the keys in it) only goes away at logout/shutdown.
    (pkgs.writeShellScriptBin "ssh-key-unlock" ''
      #!/usr/bin/env bash
      set -euo pipefail

      # `op` must stay unqualified: it's security-wrapped at
      # /run/wrappers/bin/op (programs._1password's security.wrappers
      # entry, desktop.nix) for the biometric/system-auth IPC it needs.
      # An explicit ''${pkgs} path would bypass that wrapper and fail.

      # This is autostarted right after 1Password itself (_common.nix), so
      # `op signin` can race 1Password's own startup — retry for ~30s.
      SIGNED_IN=false
      for _ in $(seq 1 15); do
        if op signin >/dev/null 2>&1; then
          SIGNED_IN=true
          break
        fi
        sleep 2
      done

      if [ "$SIGNED_IN" != true ]; then
        ${pkgs.libnotify}/bin/notify-send -u critical "ssh-key-unlock" "op signin failed — SSH keys not loaded"
        exit 1
      fi

      ITEM_LIST_JSON=$(op item list --categories "SSH Key" --vault Personal --format=json)
      mapfile -t ITEM_IDS < <(echo "$ITEM_LIST_JSON" | ${pkgs.jq}/bin/jq -r '.[].id')

      if [ "''${#ITEM_IDS[@]}" -eq 0 ]; then
        ${pkgs.libnotify}/bin/notify-send -u critical "ssh-key-unlock" "No SSH Key items found in Personal vault"
        exit 1
      fi

      LOADED=0
      for id in "''${ITEM_IDS[@]}"; do
        if op read "op://Personal/$id/private key?ssh-format=openssh" | ${pkgs.openssh}/bin/ssh-add - >/dev/null 2>&1; then
          LOADED=$((LOADED + 1))
        fi
      done

      if [ "$LOADED" -eq 0 ]; then
        ${pkgs.libnotify}/bin/notify-send -u critical "ssh-key-unlock" "Found ''${#ITEM_IDS[@]} SSH key item(s) but none loaded"
        exit 1
      fi

      ${pkgs.libnotify}/bin/notify-send "ssh-key-unlock" "Loaded $LOADED/''${#ITEM_IDS[@]} SSH key(s) into agent"
    ''
    )

    # ═══════════════════════════════════════════════════════════════════════════
    # SYSTEM UTILITIES
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.jq # JSON processor
    pkgs.yq-go # YAML processor (like jq but for YAML)
    pkgs.nvd # Nix/NixOS package version diff tool (used by nh)
    pkgs.bluez # Package needed for D-Bus files
    pkgs.seahorse # GNOME keyring GUI + SSH askpass
    pkgs.shared-mime-info # MIME type database
    pkgs.file # file type detection (used by omarchy-webapp-install)
    pkgs.glib # For gio and other utilities
    pkgs.traceroute
    pkgs.bind
    pkgs.wtype # Wayland keyboard/mouse input simulator
    pkgs.evsieve # Input device event remapping
    pkgs.socat # Hyprland socket2 monitoring (omarchy-hyprland-monitor-watch)
    pkgs.remmina # Feature-rich remote desktop client (RDP, VNC, SSH, SPICE)
    pkgs.winbox4 # MikroTik RouterOS management GUI (native Qt build, no wine)
    pkgs.rclone # Cloud storage sync (SharePoint, OneDrive, etc.)
    pkgs.wget
    pkgs.unzip
    pkgs.zip
    pkgs.p7zip # 7zip support
    pkgs.unrar # RAR archive extraction
    pkgs.yt-dlp # Video/audio downloader (also used by mpv's ytdl hook)
    pkgs.python3
    pkgs.tree # Directory tree visualization

    # Shell (zsh; oh-my-zsh + plugins are gone — zplug owns zsh)
    pkgs.zsh

    # Desktop environment & UI (omarchy's shell owns bar/lockscreen/power
    # menu/launcher/clipboard — vicinae and cliphist are gone)
    pkgs.alacritty
    pkgs.nautilus # Files (GNOME) - default file manager
    pkgs.loupe # GNOME image viewer
    # AppImage thumbnails in Nautilus (script above + thumbnailer registration)
    appimage-thumbnailer
    (pkgs.runCommand "appimage-thumbnailers" { } ''
      mkdir -p "$out/share/thumbnailers"
      cat > "$out/share/thumbnailers/appimage.thumbnailer" <<EOF
      [Thumbnailer Entry]
      Exec=${appimage-thumbnailer}/bin/appimage-thumbnailer %i %o %s
      MimeType=application/vnd.appimage;
      EOF
    '')
    pkgs.pavucontrol # PulseAudio/PipeWire volume control GUI
    pkgs.inotify-tools # omarchy-shell live-reloads ~/.config/omarchy/plugins via inotifywait
    pkgs.libxkbcommon # omarchy-shell's xkbcli enumerates keyboard layouts

    # Clipboard & Screenshots (clipboard history is omarchy's clipboard
    # plugin; wl-clip-persist keeps the clipboard alive after apps close)
    pkgs.wl-clipboard # Wayland clipboard utilities
    pkgs.wl-clip-persist # Keep clipboard after programs close
    pkgs.grim # Screenshot utility
    pkgs.slurp # Region selection
    pkgs.libnotify # For notifications (notify-send)
    # (swaync is gone — omarchy's shell owns notifications)

    # Idle daemon (lockscreen handled by quickshell) — kept for its
    # sleep hooks (loginctl lock-session before sleep, DPMS restore after).
    pkgs.hypridle

    # Inhibits idle whenever any app plays audio through PipeWire
    # (browsers, mpv, ...). Zen only holds a Wayland idle inhibitor for
    # *fullscreen* video, so windowed YouTube used to hit the 5-minute
    # omarchy-shell lock. Runs as a user service — see modules/home/services.nix.
    pkgs.wayland-pipewire-idle-inhibit

    # ═══════════════════════════════════════════════════════════════════════════
    # ANIMATED WALLPAPER & VISUAL EFFECTS
    # ═══════════════════════════════════════════════════════════════════════════
    # (awww/waypaper are gone — omarchy owns wallpapers)
    pkgs.pyprland # Scratchpads, dropdown terminals, and more

    # ═══════════════════════════════════════════════════════════════════════════
    # MODERN TERMINAL OPTIONS
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.starship # Cross-shell prompt (alternative to p10k)

    # ═══════════════════════════════════════════════════════════════════════════
    # DEVELOPMENT ENVIRONMENT TOOLS
    # ═══════════════════════════════════════════════════════════════════════════
    pkgs.devenv # Fast, declarative development environments
    pkgs.nodejs_24 # global `node` for the npm -g CLIs in ~/.npm-global (pi, codex, opencode, ...)
    pkgs.gnumake # Build tool
    pkgs.cmake # Build system
    pkgs.gcc # C/C++ compiler
    pkgs.go # Go programming language
    pkgs.postman # API development and testing tool
    pkgs.bun # Fast JavaScript runtime and toolkit
    pkgs.uv # Fast Python package manager (pip/pipx/venv replacement)

    # (nm-applet is gone here — omarchy's shell owns network status. sikt
    # gets it back as a user unit for eduroam, see modules/home/services.nix)

    # KDE Connect
    pkgs.kdePackages.kdeconnect-kde

    # Media control
    pkgs.playerctl

    # Notification sounds
    pkgs.sound-theme-freedesktop
    pkgs.libcanberra-gtk3

    # Brightness control (useful for laptops)
    pkgs.brightnessctl

    # Screenshot script with notification and save action
    (pkgs.writeShellScriptBin "screenshot" ''
      #!/usr/bin/env bash
      SCREENSHOTS_DIR="$HOME/Pictures/Screenshots"
      mkdir -p "$SCREENSHOTS_DIR"
      TIMESTAMP=$(date +%Y-%m-%d_%H-%M-%S)
      TEMP_FILE="/tmp/screenshot_$TIMESTAMP.png"

      # Take screenshot
      ${pkgs.grim}/bin/grim -g "$(${pkgs.slurp}/bin/slurp)" "$TEMP_FILE"

      if [ -f "$TEMP_FILE" ]; then
        # Copy to clipboard
        ${pkgs.wl-clipboard}/bin/wl-copy < "$TEMP_FILE"

        # Show notification with save action
        ACTION=$(${pkgs.libnotify}/bin/notify-send \
          --app-name="Screenshot" \
          --icon="$TEMP_FILE" \
          --action="save=Save" \
          --action="discard=Discard" \
          "Screenshot captured" \
          "Copied to clipboard. Click Save to keep.")

        if [ "$ACTION" = "save" ]; then
          SAVE_PATH="$SCREENSHOTS_DIR/screenshot_$TIMESTAMP.png"
          mv "$TEMP_FILE" "$SAVE_PATH"
          ${pkgs.libnotify}/bin/notify-send "Screenshot saved" "$SAVE_PATH"
        else
          rm -f "$TEMP_FILE"
        fi
      fi
    '')

    # Pretty terminal screenshots: `shot 'command'` renders a windowed PNG of the
    # command (syntax-highlighted via bat) + its output, and copies it to clipboard.
    #   shot 'ls -la'             # command + output
    #   shot -c 'ls -la'          # command only (no run)
    #   shot -s out.png 'ls -la'  # also save a copy to out.png
    (pkgs.writeShellScriptBin "shot" ''
      #!/usr/bin/env bash
      CMD_ONLY=0
      SAVE=""
      while getopts "cs:h" opt; do
        case "$opt" in
          c) CMD_ONLY=1 ;;
          s) SAVE="$OPTARG" ;;
          h) echo "Usage: shot [-c] [-s out.png] 'command'"; exit 0 ;;
          *) echo "Usage: shot [-c] [-s out.png] 'command'" >&2; exit 1 ;;
        esac
      done
      shift $((OPTIND - 1))

      if [ $# -eq 0 ]; then
        echo "Usage: shot [-c] [-s out.png] 'command'" >&2
        exit 1
      fi

      CMD="$*"
      ANSI=$(mktemp --suffix=.ansi)
      IMG=$(mktemp --suffix=.png)
      trap 'rm -f "$ANSI" "$IMG"' EXIT

      {
        printf '\033[35m❯\033[0m '
        printf '%s\n' "$CMD" | ${pkgs.bat}/bin/bat --color=always -ppl bash
        if [ "$CMD_ONLY" -eq 0 ]; then
          eval "$CMD" 2>&1
        fi
      } > "$ANSI"

      ${pkgs.charm-freeze}/bin/freeze "$ANSI" -o "$IMG" \
        --window -r 8 -p 40 -m 0 --wrap 80

      ${pkgs.wl-clipboard}/bin/wl-copy --type image/png < "$IMG"

      if [ -n "$SAVE" ]; then
        cp "$IMG" "$SAVE"
        ${pkgs.libnotify}/bin/notify-send "shot" "Saved to $SAVE and copied to clipboard"
      else
        ${pkgs.libnotify}/bin/notify-send "shot" "Copied to clipboard"
      fi
    '')

    # Notification sound daemon
    (pkgs.writeShellScriptBin "notification-sound-daemon" ''
      #!/usr/bin/env bash
      SOUND_FILE="${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/message.oga"
      # Monitor D-Bus for notifications and play a sound
      ${pkgs.dbus}/bin/dbus-monitor "interface=org.freedesktop.Notifications" | \
      while read -r line; do
        if echo "$line" | grep -q "member=Notify"; then
          ${pkgs.pipewire}/bin/pw-play "$SOUND_FILE" &
        fi
      done
    '')

    # Volume control with sound feedback
    (pkgs.writeShellScriptBin "volume-up" ''
      #!/usr/bin/env bash
      ${pkgs.wireplumber}/bin/wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+
      ${pkgs.pipewire}/bin/pw-play ${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/audio-volume-change.oga &
    '')

    (pkgs.writeShellScriptBin "volume-down" ''
      #!/usr/bin/env bash
      ${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
      ${pkgs.pipewire}/bin/pw-play ${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/audio-volume-change.oga &
    '')

    (pkgs.writeShellScriptBin "volume-mute" ''
      #!/usr/bin/env bash
      ${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
      # Only play feedback sound when unmuting (no sound when muting)
      MUTED=$(${pkgs.wireplumber}/bin/wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED && echo "yes" || echo "no")
      if [ "$MUTED" = "no" ]; then
        ${pkgs.pipewire}/bin/pw-play ${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/audio-volume-change.oga &
      fi
    '')

    # SYSTEM INFORMATION & DASHBOARD
    # ═══════════════════════════════════════════════════════════════════════════

    # Beautiful system info dashboard (like fastfetch but custom)
    (pkgs.writeShellScriptBin "system-info" ''
      #!/usr/bin/env bash
      # Catppuccin Mocha colors for output
      MAUVE='\033[38;2;203;166;247m'
      PINK='\033[38;2;245;194;231m'
      BLUE='\033[38;2;137;180;250m'
      TEAL='\033[38;2;148;226;213m'
      GREEN='\033[38;2;166;227;161m'
      YELLOW='\033[38;2;249;226;175m'
      PEACH='\033[38;2;250;179;135m'
      TEXT='\033[38;2;205;214;244m'
      SUBTEXT='\033[38;2;166;173;200m'
      RESET='\033[0m'
      BOLD='\033[1m'

      # Get system info
      HOSTNAME=$(hostname)
      KERNEL=$(uname -r)
      UPTIME=$(awk '{d=int($1/86400);h=int($1%86400/3600);m=int($1%3600/60);printf "%dd %dh %dm",d,h,m}' /proc/uptime)
      SHELL_NAME=$(basename "$SHELL")

      # CPU info
      CPU=$(grep -m1 "model name" /proc/cpuinfo | cut -d: -f2 | sed 's/^ //')
      CPU_CORES=$(nproc)
      CPU_USAGE=$(top -bn1 | grep "Cpu(s)" | awk '{print 100 - $8}' | cut -d. -f1)

      # Memory info
      MEM_TOTAL=$(free -h | awk '/^Mem:/ {print $2}')
      MEM_USED=$(free -h | awk '/^Mem:/ {print $3}')
      MEM_PERCENT=$(free | awk '/^Mem:/ {printf "%.0f", $3/$2 * 100}')

      # Disk info
      DISK_USED=$(df -h / | awk 'NR==2 {print $3}')
      DISK_TOTAL=$(df -h / | awk 'NR==2 {print $2}')
      DISK_PERCENT=$(df -h / | awk 'NR==2 {gsub(/%/,""); print $5}')

      # GPU info
      GPU=""
      if command -v nvidia-smi &>/dev/null; then
        GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)
      fi

      # NixOS info
      NIXOS_VERSION=$(nixos-version 2>/dev/null || echo "Unknown")
      NIX_GENERATIONS=$(ls -1 /nix/var/nix/profiles/system-* 2>/dev/null | wc -l)

      # Print dashboard
      echo ""
      printf "''${MAUVE}''${BOLD}╭─────────────────────────────────────────────────────╮''${RESET}\n"
      printf "''${MAUVE}│''${RESET}   ''${PINK}''${BOLD}󰣇 NixOS System Information''${RESET}                       ''${MAUVE}│''${RESET}\n"
      printf "''${MAUVE}╰─────────────────────────────────────────────────────╯''${RESET}\n"
      echo ""
      printf "  ''${BLUE}󰟀 ''${TEXT}Hostname:''${RESET}    %s\n" "$HOSTNAME"
      printf "  ''${TEAL}󰻀 ''${TEXT}Kernel:''${RESET}      %s\n" "$KERNEL"
      printf "  ''${GREEN} ''${TEXT}Uptime:''${RESET}      %s\n" "$UPTIME"
      printf "  ''${YELLOW} ''${TEXT}Shell:''${RESET}       %s\n" "$SHELL_NAME"
      printf "  ''${PEACH}󰏖 ''${TEXT}NixOS:''${RESET}       %s (%d generations)\n" "$NIXOS_VERSION" "$NIX_GENERATIONS"
      echo ""
      printf "''${MAUVE}─────────────────────────────────────────────────────────''${RESET}\n"
      echo ""
      printf "  ''${BLUE}󰍛 ''${TEXT}CPU:''${RESET}         %s\n" "$CPU"
      printf "  ''${SUBTEXT}              %d cores @ %d%% usage''${RESET}\n" "$CPU_CORES" "$CPU_USAGE"
      printf "  ''${GREEN}󰆼 ''${TEXT}Memory:''${RESET}      %s / %s (%d%%)''${RESET}\n" "$MEM_USED" "$MEM_TOTAL" "$MEM_PERCENT"
      printf "  ''${YELLOW}󰋊 ''${TEXT}Disk:''${RESET}        %s / %s (%d%%)''${RESET}\n" "$DISK_USED" "$DISK_TOTAL" "$DISK_PERCENT"
      if [ -n "$GPU" ]; then
        printf "  ''${PEACH}󰢮 ''${TEXT}GPU:''${RESET}         %s\n" "$GPU"
      fi
      echo ""
      printf "''${MAUVE}─────────────────────────────────────────────────────────''${RESET}\n"
      echo ""

      # Color palette preview
      printf "  "
      for i in {0..7}; do
        printf "\033[4%dm   \033[0m" "$i"
      done
      echo ""
      printf "  "
      for i in {0..7}; do
        printf "\033[10%dm   \033[0m" "$i"
      done
      echo ""
      echo ""
    '')

    # Quick key bindings help (keep in sync with mkBindBlock in modules/home/_common.nix)
    (pkgs.writeShellScriptBin "keybinds" ''
      #!/usr/bin/env bash
      MAUVE='\033[38;2;203;166;247m'
      PINK='\033[38;2;245;194;231m'
      BLUE='\033[38;2;137;180;250m'
      TEXT='\033[38;2;205;214;244m'
      SUBTEXT='\033[38;2;166;173;200m'
      RESET='\033[0m'
      BOLD='\033[1m'

      echo ""
      printf "''${MAUVE}''${BOLD}╭─────────────────────────────────────────────────────╮''${RESET}\n"
      printf "''${MAUVE}│''${RESET}   ''${PINK}''${BOLD}󰌌 Hyprland Key Bindings''${RESET}                         ''${MAUVE}│''${RESET}\n"
      printf "''${MAUVE}╰─────────────────────────────────────────────────────╯''${RESET}\n"
      echo ""
      printf "  ''${BLUE}''${BOLD}Applications''${RESET}\n"
      printf "  ''${TEXT}Super+T''${RESET}             ''${SUBTEXT}Terminal (Alacritty)''${RESET}\n"
      printf "  ''${TEXT}Super+B''${RESET}             ''${SUBTEXT}Browser (Zen)''${RESET}\n"
      printf "  ''${TEXT}Super+E''${RESET}             ''${SUBTEXT}File Manager (Files)''${RESET}\n"
      printf "  ''${TEXT}Super+A / Super+Space''${RESET}  ''${SUBTEXT}App launcher (omarchy menu)''${RESET}\n"
      printf "  ''${TEXT}Super+C''${RESET}             ''${SUBTEXT}Calculator''${RESET}\n"
      printf "  ''${TEXT}Super+Y / Super+Shift+Y''${RESET} ''${SUBTEXT}Dropdown terminal / btop''${RESET}\n"
      printf "  ''${TEXT}Super+O''${RESET}             ''${SUBTEXT}Obsidian''${RESET}\n"
      echo ""
      printf "  ''${BLUE}''${BOLD}Windows''${RESET}\n"
      printf "  ''${TEXT}Super+Q''${RESET}             ''${SUBTEXT}Close window''${RESET}\n"
      printf "  ''${TEXT}Super+F''${RESET}             ''${SUBTEXT}Fullscreen''${RESET}\n"
      printf "  ''${TEXT}Super+W''${RESET}             ''${SUBTEXT}Toggle floating''${RESET}\n"
      printf "  ''${TEXT}Super+J''${RESET}             ''${SUBTEXT}Toggle split direction''${RESET}\n"
      printf "  ''${TEXT}Super+Tab''${RESET}           ''${SUBTEXT}Cycle windows''${RESET}\n"
      printf "  ''${TEXT}Super+Arrows''${RESET}        ''${SUBTEXT}Move focus''${RESET}\n"
      printf "  ''${TEXT}Super+Shift+Arrows''${RESET}  ''${SUBTEXT}Resize window''${RESET}\n"
      printf "  ''${TEXT}Super+Ctrl+Arrows''${RESET}   ''${SUBTEXT}Move window''${RESET}\n"
      printf "  ''${TEXT}Super+Mouse Drag''${RESET}    ''${SUBTEXT}Move / resize window''${RESET}\n"
      echo ""
      printf "  ''${BLUE}''${BOLD}Workspaces''${RESET}\n"
      printf "  ''${TEXT}Super+1-9''${RESET}           ''${SUBTEXT}Switch to workspace''${RESET}\n"
      printf "  ''${TEXT}Super+Shift+1-9''${RESET}     ''${SUBTEXT}Move window to workspace''${RESET}\n"
      printf "  ''${TEXT}Super+S''${RESET}             ''${SUBTEXT}Special workspace (scratchpad)''${RESET}\n"
      printf "  ''${TEXT}Super+Mouse Wheel''${RESET}   ''${SUBTEXT}Scroll through workspaces''${RESET}\n"
      echo ""
      printf "  ''${BLUE}''${BOLD}Utilities''${RESET}\n"
      printf "  ''${TEXT}Super+V / Super+Ctrl+V''${RESET} ''${SUBTEXT}Clipboard history (omarchy)''${RESET}\n"
      printf "  ''${TEXT}Super+P''${RESET}             ''${SUBTEXT}Screenshot (region)''${RESET}\n"
      printf "  ''${TEXT}Print''${RESET}               ''${SUBTEXT}Screenshot (omarchy)''${RESET}\n"
      printf "  ''${TEXT}Super+L''${RESET}             ''${SUBTEXT}Power menu''${RESET}\n"
      printf "  ''${TEXT}Super+Ctrl+L''${RESET}        ''${SUBTEXT}Lock screen''${RESET}\n"
      printf "  ''${TEXT}Super+N''${RESET}             ''${SUBTEXT}Notification history''${RESET}\n"
      printf "  ''${TEXT}Super+Comma''${RESET}         ''${SUBTEXT}Dismiss notification''${RESET}\n"
      printf "  ''${TEXT}Super+Shift+B''${RESET}       ''${SUBTEXT}Toggle omarchy bar''${RESET}\n"
      printf "  ''${TEXT}Ctrl+Super+Tab''${RESET}      ''${SUBTEXT}Theme switcher''${RESET}\n"
      printf "  ''${TEXT}Super+Shift+W''${RESET}       ''${SUBTEXT}Wallpaper picker''${RESET}\n"
      printf "  ''${TEXT}Super+Shift+Space''${RESET}   ''${SUBTEXT}Switch keyboard layout''${RESET}\n"
      echo ""
      printf "  ''${BLUE}''${BOLD}Media''${RESET}\n"
      printf "  ''${TEXT}XF86 Volume''${RESET}         ''${SUBTEXT}Volume up/down/mute (with sound)''${RESET}\n"
      printf "  ''${TEXT}XF86 Media''${RESET}          ''${SUBTEXT}Play/pause, next/previous track''${RESET}\n"
      printf "  ''${TEXT}XF86 Brightness''${RESET}     ''${SUBTEXT}Brightness up/down (laptop)''${RESET}\n"
      echo ""
      printf "  ''${BLUE}''${BOLD}Gaming''${RESET}\n"
      printf "  ''${TEXT}Super+G''${RESET}             ''${SUBTEXT}Gaming mode toggle''${RESET}\n"
      echo ""
    '')

    # Gaming mode toggle script
    (pkgs.writeShellScriptBin "gaming-mode-toggle" ''
      #!/usr/bin/env bash
      STATE_FILE="/tmp/gaming-mode-state"

      # Check if gaming mode is currently enabled
      if [ -f "$STATE_FILE" ]; then
        # Currently in gaming mode, switch back to normal
        # Show bar if it was hidden
        if grep -q "bar_was_visible=1" "$STATE_FILE" 2>/dev/null; then
          ${omarchyToggleBar} off >/dev/null 2>&1 || true
        fi
        # Restore to THIS HOST's looknfeel. These values are generated from
        # the same hostConfig entry mkLooknfeelConfig reads
        # (modules/home/_common.nix), because hardcoding the desktop's set
        # here meant a Super+G round-trip silently re-enabled effects the
        # laptops deliberately turn down — dim_inactive above all, which sikt
        # sets to false and used to gain permanently after one toggle.
        # No windowrule to undo: the framework's default-opacity rule is gone
        # (windows.lua shadow in omarchy-hm.nix).
        hyprctl eval 'hl.config({
          animations = { enabled = true },
          decoration = {
            rounding         = 18,
            active_opacity   = 0.98,
            inactive_opacity = 0.90,
            dim_inactive     = ${hostDimInactive},
            dim_strength     = 0.15,
            dim_special      = 0.3,
            shadow = { enabled = ${if hostTuning.shadowEnabled then "true" else "false"}, range = ${toString hostTuning.shadowRange} },
            blur   = { enabled = true, size = ${toString hostTuning.blurSize}, passes = ${toString hostTuning.blurPasses}, special = true, popups = true },
          },
          general = {
            gaps_in     = 8,
            gaps_out    = 18,
            border_size = 3,
            col = {
              active_border   = { colors = { "rgba(cba6f7ff)", "rgba(f5c2e7ff)", "rgba(89b4faff)" }, angle = 45 },
              inactive_border = "rgba(45475aaa)",
            },
          },
        })'
        # The borderangle loop is per-host too (off on integrated graphics),
        # and gaming mode's `animations = { enabled = false }` doesn't
        # distinguish leaves, so restore the host's own setting rather than
        # letting the global re-enable bring the spinner back.
        hyprctl eval ${
          if hostTuning.borderAngleLoop then
            "'hl.animation({ leaf = \"borderangle\", enabled = true, speed = 70, bezier = \"borderRot\", style = \"loop\" })'"
          else
            "'hl.animation({ leaf = \"borderangle\", enabled = false })'"
        }
        # No `hyprctl reload` here: the workspace rules (internal-panel gaps,
        # workspace pins) are registered config-level rules and were never
        # lost — gaming mode only overwrites the global general.gaps_*, which
        # the block above restores. A reload would also risk re-firing the
        # hyprland.start autostart hook.
        # Re-register the internal panel's own gaps rule: the gaming-mode rule
        # with zeros replaced it (same selector), and the config-level rule is
        # not re-applied by anything short of a reload.
        ${lib.optionalString (hostInternalPanel != null) ''
          hyprctl eval 'hl.workspace_rule({ workspace = "m[${hostInternalPanel.output}]", gaps_in = ${toString hostInternalPanel.gapsIn}, gaps_out = ${toString hostInternalPanel.gapsOut}, border_size = ${toString hostInternalPanel.borderSize} })'
        ''}
        rm -f "$STATE_FILE"
        ${pkgs.libnotify}/bin/notify-send -u low "Gaming Mode" "Disabled - effects restored"
      else
        # Currently normal mode, switch to gaming mode.
        # Hide the bar, but only if it was visible — state lives in omarchy's
        # toggle flag, not a /tmp marker of our own. Note the arg semantics:
        # `bar-off on` CREATES the flag (bar hidden), `off` removes it.
        BAR_WAS_VISIBLE=0
        if [ ! -f "$HOME/.local/state/omarchy/toggles/bar-off" ]; then
          BAR_WAS_VISIBLE=1
          ${omarchyToggleBar} on >/dev/null 2>&1 || true
        fi
        # No dimming, no transparency: full opacity + dim off entirely
        # (incl. dim_strength/dim_special, which the normal-mode config
        # sets to 0.15/0.3 — dim_special would still dim scratchpad
        # windows otherwise). The normal-mode decoration is 0.98/0.90,
        # so this branch forces 1.0/1.0 explicitly. border_size 0 and
        # gaps 0/0: a maximized window is flush with every screen edge
        # (gaps_out 0 plus an empty monitor outer gap reads as a 1px
        # border line otherwise). No windowrule needed: the framework's
        # default-opacity rule is gone (windows.lua shadow in
        # omarchy-hm.nix).
        # NOTE: no `#` comments or `hyprctl keyword` inside this eval —
        # the Lua parser rejects both (comments are `--`; keyword needs
        # the legacy parser).
        hyprctl eval 'hl.config({
          animations = { enabled = false },
          decoration = {
            rounding         = 0,
            active_opacity   = 1.0,
            inactive_opacity = 1.0,
            dim_inactive     = false,
            dim_strength     = 0,
            dim_special      = 0,
            shadow = { enabled = false },
            blur   = { enabled = false, size = 0, passes = 0, special = false, popups = false },
          },
          general = {
            gaps_in     = 0,
            gaps_out    = 0,
            border_size = 0,
            col = {
              active_border   = "rgba(00000000)",
              inactive_border = "rgba(00000000)",
            },
          },
        })'
        # The internal panel's gaps rule (m[eDP-1]) outranks general.gaps_*
        # on a laptop, so the global zeros above do not apply there and the
        # window keeps its 3/6 gaps and 2px border. Set the same zeros as a
        # workspace rule on that selector; workspace rules beat the global.
        ${lib.optionalString (hostInternalPanel != null) ''
          hyprctl eval 'hl.workspace_rule({ workspace = "m[${hostInternalPanel.output}]", gaps_in = 0, gaps_out = 0, border_size = 0 })'
        ''}echo "bar_was_visible=$BAR_WAS_VISIBLE" > "$STATE_FILE"
        ${pkgs.libnotify}/bin/notify-send -u low "Gaming Mode" "Enabled - max performance"
      fi
    '')

    # Desktop only (autostarted from _common.nix): the LS49AG95 wakes from its
    # own standby by dropping off DP and re-appearing, and the re-appeared
    # output flaps until something re-applies the monitor config. The old
    # monitor-handler's `sleep 1; hyprctl reload` on monitoradded did exactly
    # that; dropping it (2026-09-04) is when waking started needing VT
    # switches. omarchy-hyprland-monitor-watch only reloads a *modeless*
    # monitor, and this one comes back with modes. Only the reload is kept —
    # none of monitor-handler's workspace shuffling.
    (pkgs.writeShellScriptBin "monitor-wake-kick" ''
      #!/usr/bin/env bash
      SOCKET="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
      last=0
      ${pkgs.socat}/bin/socat -U - UNIX-CONNECT:"$SOCKET" | while read -r line; do
        case $line in
          monitoradded\>\>*)
            # Our own reload can re-fire monitoradded; don't chase it.
            now=$(date +%s)
            (( now - last < 5 )) && continue
            last=$now
            sleep 1
            hyprctl reload >/dev/null
            ;;
        esac
      done
    '')

    # Mouse4 -> Enter when RuneLite is focused (evsieve daemon)
    (pkgs.writeShellScriptBin "runelite-mouse4-daemon" ''
      #!/usr/bin/env bash
      # Monitors Hyprland focus events and remaps mouse BTN_SIDE to Enter
      # only when RuneLite is the active window, using evsieve.

      # Auto-detect the active Logitech mouse by-id path. Prefers the PRO X 2
      # DEX, falls back to the first Logitech *-event-mouse found. Using by-id
      # keeps it stable across reboots/renumbering.
      find_mouse() {
        local d
        for d in /dev/input/by-id/*PRO_X_2_DEX*-event-mouse; do
          [ -e "$d" ] && { echo "$d"; return; }
        done
        for d in /dev/input/by-id/*Logitech*-event-mouse; do
          [ -e "$d" ] && { echo "$d"; return; }
        done
      }
      MOUSE_DEVICE="$(find_mouse)"
      EVSIEVE_PID=""

      cleanup() {
        [ -n "$EVSIEVE_PID" ] && kill "$EVSIEVE_PID" 2>/dev/null
        wait "$EVSIEVE_PID" 2>/dev/null
        exit 0
      }
      trap cleanup EXIT INT TERM

      start_remap() {
        if [ -z "$EVSIEVE_PID" ]; then
          # Re-detect in case the mouse was (re)connected after daemon start
          MOUSE_DEVICE="$(find_mouse)"
          [ -z "$MOUSE_DEVICE" ] && return
          sudo /run/current-system/sw/bin/evsieve --input "$MOUSE_DEVICE" grab \
            --map btn:side key:enter \
            --map btn:extra key:e \
            --output &
          EVSIEVE_PID=$!
        fi
      }

      stop_remap() {
        if [ -n "$EVSIEVE_PID" ]; then
          kill "$EVSIEVE_PID" 2>/dev/null
          wait "$EVSIEVE_PID" 2>/dev/null
          EVSIEVE_PID=""
        fi
      }

      check_window() {
        local class
        class=$(hyprctl activewindow -j | ${pkgs.jq}/bin/jq -r '.class // ""')
        if [[ "$class" == *"net-runelite"* ]]; then
          start_remap
        else
          stop_remap
        fi
      }

      # Check initial window
      check_window

      # Listen for active window changes via Hyprland IPC
      HYPR_SOCKET="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
      ${pkgs.socat}/bin/socat -U - "UNIX-CONNECT:$HYPR_SOCKET" | while IFS= read -r line; do
        case "$line" in
          activewindowv2*) check_window ;;
        esac
      done
    '')

    # monitor-handler and lid-handler are gone. Both duplicated omarchy's own
    # display handling and lost to it:
    #
    #   monitor-handler listened on the same socket2 events as omarchy's
    #   omarchy-hyprland-monitor-watch, so both ran `hyprctl reload` on every
    #   monitoradded. Worse, on monitorremoved it moved EVERY workspace onto
    #   `hyprctl monitors -j | jq '.[0].name'` — an arbitrary survivor — so
    #   unplugging one of two docked externals collapsed the whole desktop
    #   onto a single screen. Hyprland migrates orphaned workspaces on its
    #   own, and with the workspace pins in modules/home/_common.nix they
    #   come back to the right monitor when the output returns.
    #
    #   lid-handler re-enabled eDP-1 with a hardcoded `position = 'auto',
    #   scale = 1`. On sikt that discarded the `auto-left` placement on every
    #   lid open. omarchy-hyprland-monitor-clamshell (now bound to both lid
    #   edges in _common.nix) reads the configured position and scale back
    #   out of monitors.lua instead, and omarchy-hyprland-monitor-watch polls
    #   it as a suspend/resume backstop.

    # Toggle mirroring the laptop panel onto a second monitor (meeting rooms,
    # projectors, any ad-hoc external display) - bound to SUPER+M. Relies on
    # hl.monitor's merge-with-existing-rule behavior: setting only `mirror`
    # leaves mode/position/scale untouched, so toggling off restores whatever
    # monitors.lua originally seeded for a known external, or the sensible
    # preferred/auto/auto default for one that was never seeded.
    (pkgs.writeShellScriptBin "monitor-mirror-toggle" ''
      #!/usr/bin/env bash
      # Usage: monitor-mirror-toggle [output]
      # Without an argument it picks the target itself. Pass an output name
      # (e.g. DP-1) to override.
      set -euo pipefail

      # The host's primary output, as configured in hostConfig
      # (modules/home/_common.nix). May be a connector name ("DP-1") or an
      # EDID description ("desc:Philips ..."), which is why the jq below
      # matches either form.
      PRIMARY=${lib.escapeShellArg hostPrimaryOutput}

      MONITORS_JSON=$(hyprctl monitors -j)

      INTERNAL=$(echo "$MONITORS_JSON" | ${pkgs.jq}/bin/jq -r '.[] | select(.name | test("^eDP")) | .name' | head -n1)
      if [ -z "$INTERNAL" ]; then
        ${pkgs.libnotify}/bin/notify-send -t 3000 "Mirror" "No laptop screen (eDP-*) found"
        exit 1
      fi

      # Every output that isn't the laptop panel.
      externals() {
        echo "$MONITORS_JSON" | ${pkgs.jq}/bin/jq -r --arg internal "$INTERNAL" \
          '.[] | select(.name != $internal) | .name'
      }

      # ...minus the primary. `desc:` selectors are prefix matches on the EDID
      # description, the same way Hyprland resolves them.
      non_primary_externals() {
        echo "$MONITORS_JSON" | ${pkgs.jq}/bin/jq -r \
          --arg internal "$INTERNAL" --arg primary "$PRIMARY" '
          .[]
          | select(.name != $internal)
          | select(
              (.name == $primary) or
              (($primary | startswith("desc:")) and
               (.description | startswith($primary | ltrimstr("desc:"))))
              | not
            )
          | .name'
      }

      if [ -n "''${1:-}" ]; then
        EXT="$1"
      else
        # An active mirror is always its own toggle-off target, however many
        # monitors are attached — otherwise turning mirroring back off while
        # docked was impossible.
        EXT=$(echo "$MONITORS_JSON" | ${pkgs.jq}/bin/jq -r --arg internal "$INTERNAL" \
          '.[] | select(.mirrorOf == $internal) | .name' | head -n1)

        if [ -z "$EXT" ]; then
          ALL=$(externals)
          if [ -z "$ALL" ]; then
            ${pkgs.libnotify}/bin/notify-send -t 3000 "Mirror" "No second monitor connected"
            exit 1
          fi

          # Docked at a desk there are several externals and mirroring the
          # panel onto the primary is never what's wanted (that's the screen
          # already showing the real desktop). The projector/meeting-room
          # display is the non-primary one.
          CANDIDATES=$(non_primary_externals)
          COUNT=$(echo "$CANDIDATES" | grep -c . || true)
          if [ "$COUNT" -eq 1 ]; then
            EXT="$CANDIDATES"
          else
            LIST=$(echo "$ALL" | tr '\n' ' ')
            ${pkgs.libnotify}/bin/notify-send -t 5000 "Mirror" \
              "Ambiguous target among: $LIST- run monitor-mirror-toggle <output>"
            exit 1
          fi
        fi
      fi

      CURRENT_MIRROR=$(echo "$MONITORS_JSON" | ${pkgs.jq}/bin/jq -r --arg ext "$EXT" '.[] | select(.name == $ext) | .mirrorOf // "none"')

      if [ "$CURRENT_MIRROR" = "$INTERNAL" ]; then
        hyprctl eval "hl.monitor({ output = '$EXT', mirror = ''' })"
        ${pkgs.libnotify}/bin/notify-send -t 2000 "Mirror" "Extended mode restored on $EXT"
      else
        hyprctl eval "hl.monitor({ output = '$EXT', mirror = '$INTERNAL' })"
        ${pkgs.libnotify}/bin/notify-send -t 2000 "Mirror" "Mirroring $INTERNAL -> $EXT"
      fi
    '')

    # Work applications
    pkgs.teams-for-linux
    # Unofficial native Teams client in Rust/GPUI — the fast alternative to
    # the Electron teams-for-linux above. Prebuilt release, not nixpkgs; the
    # packaging notes (patchelf corrupts this binary, hence a wrapper) are in
    # the file.
    (pkgs.callPackage ../../pkgs/rusty-teams { })
    pkgs.slack
    pkgs.zoom-us
    pkgs.discord
    pkgs.telegram-desktop
    pkgs.obsidian
    pkgs.mattermost-desktop
    # Unofficial Outlook desktop client (Electron wrapper), as an alternative
    # to the `outlook` Helium --app= launcher below.
    (pkgs.callPackage ../../pkgs/prospect-mail { })
    inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
    # Helium is the default browser (mimeapps + BROWSER env + Super+B in
    # modules/home), and also backs the omarchy webapp launcher
    # (omarchy-launch-webapp, shadowed in omarchy-hm.nix) so PWAs open as
    # `helium --app=` windows. Zen remains installed as a second browser.
    # Wrapped so hardware WebGPU works — see pkgs/helium-webgpu/default.nix.
    (pkgs.callPackage ../../pkgs/helium-webgpu {
      heliumBrowser = inputs.helium-browser.packages.${pkgs.stdenv.hostPlatform.system}.default;
    })
    # Opensky: Skydive-style screen assistant, backed by 9Router (see
    # pkgs/opensky). Super+Alt+O opens it, Super+Alt+Esc stops it.
    (pkgs.callPackage ../../pkgs/opensky { })
    pkgs.eduvpn-client
    pkgs.onlyoffice-desktopeditors
    (pkgs.writeShellScriptBin "outlook" ''
      #!/usr/bin/env bash
      exec helium --app=https://outlook.office.com/mail/ "$@"
    '')

    # Development tools
    pkgs.claude-code
    # Pre-indexed code knowledge graph for AI coding agents. Exposed as the
    # `codegraph` MCP server to both Claude Code instances (declared in
    # modules/home/claude-mcp.nix); on PATH here so the CLI itself
    # (`codegraph init` / `sync` / `status`) is available per project.
    pkgs.codegraph
    # MCP servers (declared in modules/home/claude-mcp.nix). Both are only ever
    # spawned by Claude Code via absolute store paths, but keeping them on PATH
    # makes them usable by hand too (`github-mcp-server list-scopes`, the
    # mcp-nixos CLI).
    pkgs.mcp-nixos
    pkgs.github-mcp-server

    # Escape hatch: the default `claude` is routed through 9Router on k3s
    # (modules/home/claude-settings.nix merges the ANTHROPIC_* env into
    # ~/.claude/settings.json). When k3s is down, or this machine is off both
    # the home LAN and Tailscale, that backend is unreachable. Unsetting shell
    # env is NOT enough — settings.json env is applied by Claude Code itself
    # and beats it — so claude-direct passes a --settings JSON that overrides
    # every routing key back to plain Anthropic, and runs against the personal
    # OAuth login in ~/.claude. Empty-string ANTHROPIC_AUTH_TOKEN clears the
    # routed key so the OAuth credentials are used.
    (pkgs.writeShellScriptBin "claude-direct" ''
      #!/usr/bin/env bash
      set -euo pipefail
      exec claude --settings '{"env":{"ANTHROPIC_BASE_URL":"https://api.anthropic.com","ANTHROPIC_AUTH_TOKEN":"","ANTHROPIC_MODEL":"claude-sonnet-5","ANTHROPIC_DEFAULT_HAIKU_MODEL":"claude-haiku-4-5-20251001","CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY":""}}' "$@"
    '')

    # Separate Claude Code instance for a work Anthropic account, logged in
    # independently of the personal `claude`. Plain Anthropic backend (no API
    # key juggling, no proxy) — credentials live entirely under
    # CLAUDE_CONFIG_DIR (~/.claude-work/.credentials.json, no OS keychain
    # involved on Linux), so this is fully isolated from ~/.claude. Run
    # `wclaude` once and `/login` with the work account; after that it just
    # works like `claude` does for the personal account.
    (pkgs.writeShellScriptBin "wclaude" ''
      #!/usr/bin/env bash
      set -euo pipefail

      # Plain Anthropic OAuth login for the work account — the 9Router env in
      # ~/.claude/settings.json (modules/home/claude-settings.nix) must NOT
      # apply here, or work traffic would go through the personal router. It
      # never does: this instance runs with its own CLAUDE_CONFIG_DIR.
      unset ANTHROPIC_BASE_URL ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY \
        ANTHROPIC_MODEL ANTHROPIC_DEFAULT_OPUS_MODEL \
        ANTHROPIC_DEFAULT_SONNET_MODEL ANTHROPIC_DEFAULT_HAIKU_MODEL \
        CLAUDE_CODE_SUBAGENT_MODEL

      export CLAUDE_CONFIG_DIR="$HOME/.claude-work"
      mkdir -p "$CLAUDE_CONFIG_DIR"

      # SKILLS: shared with the main ~/.claude instance via symlink. Skills
      # store no absolute paths, so this is safe and stays in sync.
      [ -e "$HOME/.claude/skills" ] && ln -sfn "$HOME/.claude/skills" "$CLAUDE_CONFIG_DIR/skills" || true

      # PLUGINS: can NOT be symlinked — each marketplace records an absolute
      # installLocation that must resolve inside *this* config dir, so a shared
      # symlink fails validation ("corrupted installLocation"). Seed an
      # independent copy with the paths rewritten, only when missing (or when an
      # old broken symlink is present). Tolerant of a missing source.
      if [ -d "$HOME/.claude/plugins" ] && { [ -L "$CLAUDE_CONFIG_DIR/plugins" ] || [ ! -e "$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json" ]; }; then
        rm -rf "$CLAUDE_CONFIG_DIR/plugins"
        cp -r "$HOME/.claude/plugins" "$CLAUDE_CONFIG_DIR/plugins" || true
        for f in "$CLAUDE_CONFIG_DIR"/plugins/*.json; do
          [ -f "$f" ] && sed -i "s|$HOME/.claude/plugins|$CLAUDE_CONFIG_DIR/plugins|g" "$f" || true
        done
      fi

      # MCP servers (codegraph, chrome-devtools, …) are declared in
      # modules/home/claude-mcp.nix and merged into $CLAUDE_CONFIG_DIR/.claude.json
      # by that module's activation — no `claude mcp add` here.

      exec claude "$@"
    '')


  ]
  ++ lib.optionals (!isWorkHost) [
    # ═══════════════════════════════════════════════════════════════════════════
    # GAMING & ENTERTAINMENT (excluded on work hosts)
    # ═══════════════════════════════════════════════════════════════════════════
    (pkgs.callPackage ../../curseforge.nix { })
    pkgs.prismlauncher
    # Lutris wrapped to prevent glib module conflicts with Proton
    (pkgs.symlinkJoin {
      name = "lutris-wrapped";
      paths = [ pkgs.lutris ];
      buildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/lutris --set GIO_MODULE_DIR ""
      '';
    })
    (pkgs.retroarch.withCores (
      cores: with cores; [
        mupen64plus # Nintendo 64
        parallel-n64 # Nintendo 64 (ParaLLEl - better accuracy, Vulkan)
      ]
    ))
    pkgs.eden # Switch emulator (Yuzu/Sudachi fork)
    pkgs.mpv
    pkgs.qbittorrent
    pkgs.bolt-launcher # OSRS launcher (RuneLite, HDOS, official client)
    pkgs.edmarketconnector # Elite Dangerous market data uploader
    # X11 tools removed: running Wayland, these only work under XWayland
    pkgs.wineWow64Packages.stagingFull
    pkgs.winetricks
  ]
  ++ [
    # Work tools (Sikt/Zino)
    (pkgs.callPackage ../../curitz.nix { }) # ncurses Zino client, reads ~/.ritz.tcl (needs EduVPN)
    pkgs.wireguard-tools
    pkgs.kubectl
    pkgs.k9s
    pkgs.sops

  ]
  ++ lib.optionals (!isWorkHost) [
    # ═══════════════════════════════════════════════════════════════════════════
    # PERSONAL PACKAGES (excluded on work hosts)
    # ═══════════════════════════════════════════════════════════════════════════

    # 3D Printing
    # OrcaSlicer wrapped with zink to fix NVIDIA Wayland preview rendering
    (pkgs.symlinkJoin {
      name = "orca-slicer-wrapped";
      paths = [ pkgs.orca-slicer ];
      buildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/orca-slicer \
          --set __GLX_VENDOR_LIBRARY_NAME mesa \
          --set __EGL_VENDOR_LIBRARY_FILENAMES /run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json \
          --set MESA_LOADER_DRIVER_OVERRIDE zink \
          --set GALLIUM_DRIVER zink \
          --set WEBKIT_DISABLE_DMABUF_RENDERER 1
      '';
    })

    # Simulators
    # God's Eye View (https://github.com/bilawalsidhu/gods-eye-view) — real-data
    # spy-satellite simulator, a Vite + CesiumJS web app run via `npm run dev`,
    # not a nix package. Kept as a mutable git checkout (fast-moving app, heavy
    # Cesium dependency tree) rather than a buildNpmPackage derivation. Needs
    # Node >=24.14<25 or >=26<27 — referenced by full path so a future change
    # to the global node (packages.nix, nodejs_24) can't break it.
    # No autostart: this only runs when the `gods-eye-view` command is invoked.
    (pkgs.writeShellScriptBin "gods-eye-view" ''
      #!/usr/bin/env bash
      set -euo pipefail

      DIR="$HOME/.local/share/gods-eye-view"
      NPM="${pkgs.nodejs_24}/bin/npm"

      if [ ! -d "$DIR/.git" ]; then
        echo "gods-eye-view: cloning to $DIR..."
        ${pkgs.git}/bin/git clone https://github.com/bilawalsidhu/gods-eye-view.git "$DIR"
      fi

      cd "$DIR"

      if [ "''${1:-}" = "--update" ]; then
        shift
        echo "gods-eye-view: updating..."
        ${pkgs.git}/bin/git pull --ff-only
        rm -rf node_modules
      fi

      if [ ! -d node_modules ]; then
        echo "gods-eye-view: installing dependencies (npm ci)..."
        # puppeteer is a devDependency used only by test/qa scripts, not the
        # dev server; skip its Chromium download so npm ci works offline of
        # the npm registry itself.
        PUPPETEER_SKIP_DOWNLOAD=true "$NPM" ci
      fi

      exec "$NPM" run dev -- --open "$@"
    '')

    # Distributed computing
    # BOINC wrapped so all binaries (boinc, boinc_client, boincmgr, boinccmd)
    # see /run/opengl-driver/lib in LD_LIBRARY_PATH. Without this, GPU detection
    # fails ("NVIDIA: libcuda.so: cannot open shared object file") unless BOINC
    # happens to be launched from an environment that already set LD_LIBRARY_PATH.
    (pkgs.symlinkJoin {
      name = "boinc-wrapped";
      paths = [ pkgs.boinc ];
      buildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        for prog in boinc boinc_client boincmgr boinccmd boincscr; do
          if [ -f "$out/bin/$prog" ]; then
            wrapProgram "$out/bin/$prog" \
              --prefix LD_LIBRARY_PATH : /run/opengl-driver/lib
          fi
        done
      '';
    })
    pkgs.boinctui # BOINC terminal UI
    pkgs.fahclient # Folding@home client
    (import ../../fresco.nix { inherit pkgs; }) # Modern BOINC manager GUI (Tauri)

    # BOINC Manager wrapper: uses ~/boinc as data directory, starts in advanced mode.
    # GDK_BACKEND=x11 forces XWayland to avoid wxWidgets/Pango font crash on native Wayland.
    # (LD_LIBRARY_PATH is now baked into the BOINC binaries above, no longer needed here.)
    (pkgs.writeShellScriptBin "boinc-manager" ''
      export GDK_BACKEND=x11
      exec boincmgr -a -d "$HOME/boinc" "$@"
    '')

    # Cryptocurrency
    pkgs.gridcoin-research # Gridcoin wallet
    # Smart launcher: uses ~/games/GridCoin/GridCoinResearch as data dir when present,
    # falls back to upstream default (~/.GridcoinResearch/) otherwise.
    (pkgs.writeShellScriptBin "gridcoin-wallet" ''
      DATADIR="$HOME/games/GridCoin/GridCoinResearch"
      if [ -d "$DATADIR" ]; then
        exec ${pkgs.gridcoin-research}/bin/gridcoinresearch -datadir="$DATADIR" "$@"
      else
        exec ${pkgs.gridcoin-research}/bin/gridcoinresearch "$@"
      fi
    '')
    pkgs.sparrow # Sparrow Bitcoin wallet
    pkgs.ledger-live-desktop # Ledger hardware wallet

    # Proton-GE management (auto-update latest version)
    pkgs.protonup-ng
  ]
  ++ [
    # Flake-based rebuild script
    (pkgs.writeShellScriptBin "nixos-rebuild-flake" ''
      #!/usr/bin/env bash
      set -e

      CONFIG_DIR="/home/gjermund/nix-config"
      SILENT=false
      FORCE_BOOT=false

      # Parse arguments
      ARGS=()
      for arg in "$@"; do
        case $arg in
          -s|--silent)
            SILENT=true
            ;;
          -b|--boot)
            FORCE_BOOT=true
            ;;
          *)
            ARGS+=("$arg")
            ;;
        esac
      done

      # Check if we're in a git repo
      if [ ! -d "$CONFIG_DIR/.git" ]; then
        echo "Error: $CONFIG_DIR is not a git repository"
        exit 1
      fi

      # Integrate CI's flake.lock BEFORE building, not just before pushing.
      # CI bumps the lock on a schedule and pushes it, so a host that has not
      # pulled builds against an older lock — including paths CI already built
      # and pushed to Cachix. Pulling first lets those substitute instead of
      # compiling locally work that has already been done.
      #
      # Only when the tree is clean: `git pull --rebase` refuses unstaged or
      # staged changes to tracked files, and nrs is normally run with local
      # edits. In that case the post-commit pull further down still runs once
      # the tree is clean. Untracked files do not block a rebase, so they are
      # excluded from the check rather than treated as a reason to skip.
      #
      # This sits above the CurseForge update because that step edits a tracked
      # file, which would make the tree dirty and defeat the check. Skipped in
      # silent mode, matching the rest of the script: silent means "build only,
      # touch no git state", and the final git block exits early there too.
      if [ "$SILENT" = false ] &&
         [ -z "$(git -C "$CONFIG_DIR" status --porcelain --untracked-files=no)" ]; then
        echo "Pulling latest CI flake.lock..."
        if ! git -C "$CONFIG_DIR" pull --rebase; then
          # A conflicting rebase here would leave every later git step in the
          # script operating mid-rebase. Abort back to the local commit and
          # build that instead; the post-commit pull still reconciles later,
          # and by then the work is committed so nothing is lost.
          if [ -d "$(git -C "$CONFIG_DIR" rev-parse --path-format=absolute --git-path rebase-merge)" ] ||
             [ -d "$(git -C "$CONFIG_DIR" rev-parse --path-format=absolute --git-path rebase-apply)" ]; then
            git -C "$CONFIG_DIR" rebase --abort || true
          fi
          echo "Warning: pull failed; building against the local commit."
        fi
      fi

      # Auto-update CurseForge version from Arch AUR (skip in silent mode)
      if [ "$SILENT" = false ]; then
        echo "Checking for CurseForge updates..."
        NIX_FILE="$CONFIG_DIR/curseforge.nix"
        if [ -f "$NIX_FILE" ]; then
          AUR_VERSION=$(${pkgs.curl}/bin/curl -sf "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=curseforge" | grep "^pkgver=" | cut -d= -f2 || true)
          if [ -n "$AUR_VERSION" ]; then
            VERSION="''${AUR_VERSION//_/-}"
            CURRENT=$(grep 'version = "' "$NIX_FILE" | ${pkgs.gnused}/bin/sed 's/.*version = "\(.*\)";/\1/')
            if [ "$VERSION" != "$CURRENT" ]; then
              echo "CurseForge update available: $CURRENT -> $VERSION"
              URL="https://curseforge.overwolf.com/electron/linux/CurseForge_''${VERSION}_amd64.deb"
              HASH=$(nix-prefetch-url "$URL" 2>/dev/null || true)
              if [ -n "$HASH" ]; then
                ${pkgs.gnused}/bin/sed -i "s/version = \".*\";/version = \"$VERSION\";/" "$NIX_FILE"
                ${pkgs.gnused}/bin/sed -i "s/sha256 = \".*\";/sha256 = \"$HASH\";/" "$NIX_FILE"
                echo "CurseForge updated to $VERSION"
              fi
            else
              echo "CurseForge is up to date ($VERSION)"
            fi
          fi
        fi
      fi

      # Auto-update Epic Games Launcher (skip in silent mode, same reason as
      # CurseForge above: silent means "build only, touch no git state").
      #
      # Only on desktop: the package is imported by hosts/desktop/eac.nix, so
      # prefetching the 170 MB AppImage just to hash it on a laptop would be
      # pure waste. A laptop bump would also be harmless but pointless.
      #
      # Epic's stable installer URL 302s to the newest build, so both the
      # version AND the build tag come out of the Location header:
      #   .../Builds/EGLv2/<version>%2B<build>/Linux/EpicGamesLauncher-x86_64.AppImage
      # (`%2B` is a URL-encoded `+`; the two fields are split apart for the
      # file, which keeps `version` and `build` as separate attributes.)
      if [ "$SILENT" = false ] && [ "$(hostname)" = "desktop" ]; then
        echo "Checking for Epic Games Launcher updates..."
        EGL_FILE="$CONFIG_DIR/pkgs/epic-games-launcher/default.nix"
        if [ -f "$EGL_FILE" ]; then
          EGL_TAG=$(${pkgs.curl}/bin/curl -sIL \
            "https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncher-x86_64.AppImage" |
            ${pkgs.gnugrep}/bin/grep -i '^location:' | tail -1 | tr -d '\r' |
            ${pkgs.gnused}/bin/sed -nE 's#.*/Builds/EGLv2/([^/]+)/Linux/.*#\1#p' || true)
          if [ -n "$EGL_TAG" ]; then
            EGL_VERSION=$(echo "$EGL_TAG" | ${pkgs.gnused}/bin/sed 's/%2B.*//')
            EGL_BUILD=$(echo "$EGL_TAG" | ${pkgs.gnused}/bin/sed 's/.*%2B//')
            CURRENT_EGL=$(grep 'version = "' "$EGL_FILE" | ${pkgs.gnused}/bin/sed 's/.*version = "\(.*\)";/\1/')
            if [ "$EGL_VERSION" != "$CURRENT_EGL" ]; then
              echo "Epic Games Launcher update available: $CURRENT_EGL -> $EGL_VERSION+$EGL_BUILD"
              EGL_URL="https://content-download-egs.distro.on.epicgames.com/Builds/EGLv2/''${EGL_VERSION}%2B''${EGL_BUILD}/Linux/EpicGamesLauncher-x86_64.AppImage"
              # SRI hash from the store, not nix-prefetch-url: the file's
              # `hash` field is SRI base64, and this writes the same form back.
              EGL_HASH=$(nix store prefetch-file --json "$EGL_URL" 2>/dev/null |
                ${pkgs.jq}/bin/jq -r '.hash // empty' || true)
              if [ -n "$EGL_HASH" ]; then
                ${pkgs.gnused}/bin/sed -i "s/version = \".*\";/version = \"$EGL_VERSION\";/" "$EGL_FILE"
                ${pkgs.gnused}/bin/sed -i "s/build = \".*\";/build = \"$EGL_BUILD\";/" "$EGL_FILE"
                ${pkgs.gnused}/bin/sed -i "s|hash = \".*\";|hash = \"$EGL_HASH\";|" "$EGL_FILE"
                echo "Epic Games Launcher updated to $EGL_VERSION+$EGL_BUILD"
              else
                echo "Warning: could not hash the new Epic Games Launcher build; leaving $CURRENT_EGL in place."
              fi
            else
              echo "Epic Games Launcher is up to date ($EGL_VERSION)"
            fi
          fi
        fi
      fi

      # Auto-update Rusty Teams (skip in silent mode, same reason as the two
      # above: silent means "build only, touch no git state").
      #
      # Runs on every host, unlike Epic: pkgs/rusty-teams is in the shared
      # package list, so all three hosts install it and all three would show a
      # stale build. The check without an update is a single HTTPS request
      # (~200 ms); with one it downloads the .deb the build was about to fetch
      # anyway, so the prefetch is not wasted.
      #
      # /releases/latest, not the releases API: it resolves to the newest
      # non-prerelease tag, so the v0.11.0-nightly.* builds are skipped without
      # any filtering here, and it needs no auth token (the API allows 60
      # unauthenticated requests per hour per IP, which two hosts behind one
      # NAT share).
      if [ "$SILENT" = false ]; then
        echo "Checking for Rusty Teams updates..."
        RT_FILE="$CONFIG_DIR/pkgs/rusty-teams/default.nix"
        if [ -f "$RT_FILE" ]; then
          RT_VERSION=$(${pkgs.curl}/bin/curl -sIL \
            "https://github.com/danieldaeschle/rusty-teams/releases/latest" |
            ${pkgs.gnugrep}/bin/grep -i '^location:' | tail -1 | tr -d '\r' |
            ${pkgs.gnused}/bin/sed -nE 's#.*/releases/tag/v([0-9]+\.[0-9]+\.[0-9]+)$#\1#p' || true)
          CURRENT_RT=$(${pkgs.gnugrep}/bin/grep 'version = "' "$RT_FILE" |
            ${pkgs.gnused}/bin/sed 's/.*version = "\(.*\)";/\1/')
          # sort -V, not `!=`: a retag or a yanked release can make the
          # "latest" tag older than what is pinned, and this must never
          # silently downgrade. Epic above gets away with `!=` only because
          # its redirect always moves forward.
          if [ -n "$RT_VERSION" ] && [ -n "$CURRENT_RT" ] &&
             [ "$(printf '%s\n%s\n' "$CURRENT_RT" "$RT_VERSION" | sort -V | tail -1)" = "$RT_VERSION" ] &&
             [ "$RT_VERSION" != "$CURRENT_RT" ]; then
            echo "Rusty Teams update available: $CURRENT_RT -> $RT_VERSION"
            RT_URL="https://github.com/danieldaeschle/rusty-teams/releases/download/v''${RT_VERSION}/rusty-teams-''${RT_VERSION}-linux-x86_64.deb"
            # SRI hash from the store: the file's `hash` field is SRI base64,
            # and this writes the same form back.
            RT_HASH=$(nix store prefetch-file --json "$RT_URL" 2>/dev/null |
              ${pkgs.jq}/bin/jq -r '.hash // empty' || true)
            if [ -n "$RT_HASH" ]; then
              ${pkgs.gnused}/bin/sed -i "s/version = \".*\";/version = \"$RT_VERSION\";/" "$RT_FILE"
              ${pkgs.gnused}/bin/sed -i "s|hash = \".*\";|hash = \"$RT_HASH\";|" "$RT_FILE"
              echo "Rusty Teams updated to $RT_VERSION"
            else
              echo "Warning: could not hash Rusty Teams $RT_VERSION; leaving $CURRENT_RT in place."
            fi
          else
            echo "Rusty Teams is up to date ($CURRENT_RT)"
          fi
        fi
      fi

      # Detect hostname to select the correct flake output
      HOSTNAME=$(hostname)

      # Check if kernel, systemd, or NVIDIA driver version changed. These can't
      # be applied to a live system: kernel/systemd risk a D-Bus restart / hang,
      # and an NVIDIA driver bump leaves the loaded kernel module mismatched
      # against the new userspace libs until reboot (breaks CUDA, the container
      # CDI generator, and can crash the session). All require 'boot' + reboot.
      USE_BOOT=false
      # With --boot the mode is already decided; skip the change detection
      # (it only exists to prompt for boot mode when kernel/systemd/nvidia
      # change, which a forced boot makes moot).
      if [ "$SILENT" = false ] && [ "$FORCE_BOOT" = false ]; then
        echo "Checking for kernel/systemd/nvidia changes..."
        CURRENT_KERNEL=$(uname -r)
        CURRENT_SYSTEMD=$(systemctl --version 2>/dev/null | head -1 | ${pkgs.gnugrep}/bin/grep -oP '\(\K[^)]+' || systemctl --version 2>/dev/null | head -1 | ${pkgs.gawk}/bin/awk '{print $2}')

        # Use nix eval to query versions without building.
        # Compare against modDirVersion, not version: `version` is the upstream
        # release name ("7.3") while `uname -r` reports UTS_RELEASE ("7.3.0"),
        # so the plain version only ever matches on patches that carry a
        # four-part number and warns about a "new kernel" on every .0.
        NEW_KERNEL=$(nix eval "$CONFIG_DIR#nixosConfigurations.$HOSTNAME.config.boot.kernelPackages.kernel.modDirVersion" --raw 2>/dev/null || true)
        NEW_SYSTEMD=$(nix eval "$CONFIG_DIR#nixosConfigurations.$HOSTNAME.config.systemd.package.version" --raw 2>/dev/null || true)

        CHANGES=""
        if [ -n "$NEW_KERNEL" ] && [ "$NEW_KERNEL" != "$CURRENT_KERNEL" ]; then
          CHANGES="kernel: $CURRENT_KERNEL -> $NEW_KERNEL"
        fi
        if [ -n "$NEW_SYSTEMD" ] && [ "$NEW_SYSTEMD" != "$CURRENT_SYSTEMD" ]; then
          [ -n "$CHANGES" ] && CHANGES="$CHANGES, "
          CHANGES="''${CHANGES}systemd: $CURRENT_SYSTEMD -> $NEW_SYSTEMD"
        fi

        # NVIDIA driver: only relevant when the module is currently loaded
        # (skips Intel-only hosts, where hardware.nvidia isn't configured).
        if [ -r /sys/module/nvidia/version ]; then
          CURRENT_NVIDIA=$(cat /sys/module/nvidia/version 2>/dev/null || true)
          NEW_NVIDIA=$(nix eval "$CONFIG_DIR#nixosConfigurations.$HOSTNAME.config.hardware.nvidia.package.version" --raw 2>/dev/null || true)
          if [ -n "$NEW_NVIDIA" ] && [ "$NEW_NVIDIA" != "$CURRENT_NVIDIA" ]; then
            [ -n "$CHANGES" ] && CHANGES="$CHANGES, "
            CHANGES="''${CHANGES}nvidia: $CURRENT_NVIDIA -> $NEW_NVIDIA"
          fi
        fi

        if [ -n "$CHANGES" ]; then
          echo ""
          echo "⚠  Version changes detected: $CHANGES"
          echo "   These can't be applied live (D-Bus restart / driver mismatch)."
          echo ""
          read -rp "Use 'boot' instead of 'switch'? (reboot required) [Y/n] " REPLY || REPLY="n"
          case "''${REPLY:-Y}" in
            [nN]*) USE_BOOT=false ;;
            *) USE_BOOT=true ;;
          esac
        else
          echo "No kernel/systemd/nvidia changes detected, safe to switch live."
        fi
      fi

      # Forced boot mode: override whatever the detection decided.
      if [ "$FORCE_BOOT" = true ]; then
        USE_BOOT=true
      fi

      # Keep zram swap active during the build — switching it off here removes
      # the memory-overflow safety net during memory-heavy nix builds and can
      # lock up the machine. NixOS's systemd-zram-setup@zram0 service handles
      # reconfiguration itself on the rare occasion zram settings change.

      # Run nh os switch/boot with flake
      if [ "$SILENT" = true ]; then
        if [ "$FORCE_BOOT" = true ]; then
          nh os boot -H "$HOSTNAME" "$CONFIG_DIR" "''${ARGS[@]}" || {
            echo "nh os boot failed"
            exit 1
          }
        else
          nh os switch -H "$HOSTNAME" "$CONFIG_DIR" "''${ARGS[@]}" || {
            echo "nh os switch failed"
            exit 1
          }
        fi
        # Silent mode: skip git operations, exit here
        exit 0
      elif [ "$USE_BOOT" = true ]; then
        echo "Running nh os boot for host '$HOSTNAME'..."
        nh os boot --ask -H "$HOSTNAME" "$CONFIG_DIR" "''${ARGS[@]}" || {
          echo "nh os boot failed, not committing changes"
          exit 1
        }
        echo ""
        echo "✓ New configuration set as boot default. Reboot to activate."
      else
        echo "Running nh os switch for host '$HOSTNAME'..."
        nh os switch --ask -H "$HOSTNAME" "$CONFIG_DIR" "''${ARGS[@]}" || {
          echo "nh os switch failed, not committing changes"
          exit 1
        }
      fi

      # Quickshell auto-reloads on config changes

      # If successful, commit and push as the regular user
      cd "$CONFIG_DIR"

      # Stage modifications and deletions of already-tracked files (always safe).
      git add -u

      # New (untracked) files are staged only after explicit confirmation, so a
      # stray file — an accidentally-created ~ dir, a dumped secret, an .env —
      # can never be silently committed and pushed again. Respects .gitignore.
      UNTRACKED=$(git ls-files --others --exclude-standard)
      if [ -n "$UNTRACKED" ]; then
        echo ""
        echo "⚠  New untracked files detected:"
        echo "$UNTRACKED" | ${pkgs.gnused}/bin/sed 's/^/     /'
        echo ""
        read -rp "Add these new files to the commit? [y/N] " ADD_NEW || ADD_NEW="N"
        case "''${ADD_NEW:-N}" in
          [yY]*) git add -A ;;
          *) echo "   Leaving new files unstaged (not committed)." ;;
        esac
      fi

      # Nothing staged? Then there's nothing to commit.
      if git diff --cached --quiet; then
        echo "No changes to commit"
        # Still integrate CI's flake.lock commit. This is the common path when
        # nrs is run purely to pick up a lock CI pushed: no config edits, so
        # nothing is staged, and the pull below (after the commit) would never
        # be reached. Safe to rebase here because nothing is staged; untracked
        # files do not block a rebase.
        git pull --rebase || echo "Warning: pull --rebase failed. Nothing staged, so there is nothing to push."
        exit 0
      fi

      # Generate dynamic commit message based on changes
      CHANGED_FILES=$(git diff --cached --name-only)
      DIFF_STAT=$(git diff --cached --stat --stat-width=80 | tail -1)

      # Analyze the diff for meaningful changes
      DIFF_CONTENT=$(git diff --cached -U0)

      # Extract added packages (lines starting with + containing pkgs.)
      ADDED_PKGS=$(echo "$DIFF_CONTENT" | grep -E '^[+].*pkgs[.]' | grep -v '^[+][+][+]' | sed 's/.*pkgs[.]\([a-zA-Z0-9_-]*\).*/\1/' | sort -u | head -5 | tr '\n' ', ' | sed 's/,$//')

      # Extract removed packages
      REMOVED_PKGS=$(echo "$DIFF_CONTENT" | grep -E '^[-].*pkgs[.]' | grep -v '^[-][-][-]' | sed 's/.*pkgs[.]\([a-zA-Z0-9_-]*\).*/\1/' | sort -u | head -5 | tr '\n' ', ' | sed 's/,$//')

      # Build commit message
      COMMIT_MSG=""

      if [ -n "$ADDED_PKGS" ] && [ -n "$REMOVED_PKGS" ]; then
        COMMIT_MSG="Add $ADDED_PKGS; Remove $REMOVED_PKGS"
      elif [ -n "$ADDED_PKGS" ]; then
        COMMIT_MSG="Add $ADDED_PKGS"
      elif [ -n "$REMOVED_PKGS" ]; then
        COMMIT_MSG="Remove $REMOVED_PKGS"
      else
        # Check for config changes in specific files
        if echo "$CHANGED_FILES" | grep -qE "hyprland\.(conf|lua)"; then
          COMMIT_MSG="Update Hyprland config"
        elif echo "$CHANGED_FILES" | grep -q "alacritty"; then
          COMMIT_MSG="Update Alacritty config"
        elif echo "$CHANGED_FILES" | grep -q "waybar"; then
          COMMIT_MSG="Update Waybar config"
        elif echo "$CHANGED_FILES" | grep -q "configuration.nix"; then
          COMMIT_MSG="Update NixOS configuration"
        else
          COMMIT_MSG="Update config"
        fi
      fi

      # Add file count info
      FILE_COUNT=$(echo "$CHANGED_FILES" | wc -l)
      if [ "$FILE_COUNT" -gt 1 ]; then
        COMMIT_MSG="$COMMIT_MSG ($FILE_COUNT files)"
      fi

      # Commit
      git commit -m "$COMMIT_MSG"
      echo "Changes committed: $COMMIT_MSG"

      # CI commits flake.lock on its own schedule, so our push is rejected as
      # non-fast-forward unless we integrate its commit first. Rebase rather
      # than merge so the history stays linear; otherwise every CI lock update
      # leaves a merge commit behind.
      #
      # This runs AFTER the commit, not before `nh os switch`: nrs is normally
      # run with uncommitted edits, and `git pull --rebase` refuses a dirty
      # tree. Committing first makes the tree clean, so the rebase applies here.
      git pull --rebase || {
        if [ -d "$(git rev-parse --git-path rebase-merge)" ] ||
           [ -d "$(git rev-parse --git-path rebase-apply)" ]; then
          echo "Warning: rebase stopped on a conflict (likely flake.lock vs CI)."
          echo "         Your commit is safe: 'main' still points at it."
          echo "         Recover with:  git rebase --abort   # drop CI's lock, re-run nrs"
          echo "         or reconcile flake.lock, 'git add' it, then 'git rebase --continue'."
          exit 1
        fi
        echo "Warning: could not reach the remote to rebase (offline?). Continuing;"
        echo "         the push below will also fail if the remote is still unreachable."
      }

      # Push to remote (if configured)
      if git remote | grep -q .; then
        echo "Pushing to remote..."
        git push || echo "Warning: Push failed, but rebuild was successful"
      else
        echo "No remote configured, skipping push"
      fi
    '')
  ];
}
