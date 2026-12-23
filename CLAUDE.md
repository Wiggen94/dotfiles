# NixOS Hyprland Configuration

Gjermund's NixOS configuration with Hyprland as the window manager. Supports multiple machines via Nix flakes.

Prefer Codegraph MCP for code exploration and dependency tracing. Use direct
reads and text search for exact matches or when the index is incomplete.

## System Overview

- **OS**: NixOS 25.11 (unstable)
- **WM**: Hyprland (Wayland compositor, omarchy-managed)
- **Shell**: Zsh with zplug (omarchy) + Starship prompt
- **Terminal**: Alacritty
- **Bar**: Omarchy shell (Quickshell-based)
- **App Launcher**: Omarchy menu (Super+A / Super+Space)
- **File Manager**: Nautilus (GUI), Yazi (terminal)
- **Browser**: Helium (default), Zen (second browser)
- **Editor**: Neovim (via nixvim) + VSCode
- **Dotfiles**: Managed by Home Manager

## Hosts

| Host | GPU | Monitor | Scale | Terminal | Notes |
|------|-----|---------|-------|----------|-------|
| `desktop` | RTX 5070 Ti (standalone) | 5120x1440@240Hz | 1.0 | Alacritty | VRR enabled, has WiFi. Runs CachyOS's signed EAC kernel with Secure Boot enforced (Fortnite), see "Fortnite / Easy Anti-Cheat" |
| `laptop` | Intel + NVIDIA (Prime) | 2560x1440@60Hz | 1.33 | Alacritty | Power management, has WiFi |
| `sikt` | Intel (integrated) | External monitors | 1.0 (all) | Alacritty | Work laptop (Sikt), has WiFi |

## Directory Structure

```
nix-config/
├── flake.nix                 # Defines hosts and inputs
├── flake.lock                # Pinned dependencies
├── modules/
│   ├── common.nix            # Thin aggregator — imports system/*.nix
│   ├── home.nix              # Thin aggregator — imports home/*.nix
│   ├── omarchy.nix           # Omarchy system module (zplug, portal, podman off, app trims)
│   ├── omarchy-hm.nix        # Omarchy HM overrides (hm.lua, shadows)
│   ├── system/               # System config split by domain
│   │   ├── nix.nix           # Nix settings, caches, overlays, nix-ld, comma
│   │   ├── boot.nix          # Bootloader, kernel, plymouth, tmpfs, sysctl (memory mgmt owned by omarchy)
│   │   ├── networking.nix    # NetworkManager, DNS, WireGuard, Tailscale, firewall, SSH
│   │   ├── hardware.nix      # Bluetooth, firmware, disk health, graphics, kvikk
│   │   ├── desktop.nix       # Portal, keyring, file services, docker, 1Password
│   │   ├── shell.nix         # Zsh aliases (via /etc/zshrc), locale/timezone
│   │   ├── gaming.nix        # Steam, gamescope, ananicy (not sikt); Folding@home (desktop only)
│   │   ├── users.nix         # User account, sudo, polkit, ssh agent, env vars
│   │   ├── power.nix         # Laptop power mgmt + low-battery notifier (isLaptopHost)
│   │   ├── neovim.nix        # programs.nixvim (LazyVim-like)
│   │   ├── waydroid.nix      # Waydroid + NVIDIA acceleration (desktop; NOT imported since 2026-12-05, see Waydroid)
│   │   └── packages.nix      # environment.systemPackages + custom scripts (nrs, etc.)
│   └── home/                 # Home Manager config split by domain
│       ├── _common.nix       # Shared helpers: per-host config + Hyprland Lua fragments (imported, not a module)
│       ├── base.nix          # Home identity, dconf
│       ├── desktop.nix       # Desktop entries, mimeapps
│       ├── programs.nix      # git, ssh, yazi, starship, lazygit, vscode
│       └── services.nix      # protonup auto-update, TESS miner
├── hosts/
│   ├── desktop/
│   │   ├── default.nix       # Desktop-specific (games mount)
│   │   ├── nvidia.nix        # Standalone NVIDIA config
│   │   ├── eac.nix           # CachyOS-signed EAC kernel + Epic launcher (Fortnite)
│   │   └── hardware-configuration.nix
│   ├── laptop/
│   │   ├── default.nix       # Laptop-specific (power, lid)
│   │   ├── nvidia-prime.nix  # Intel + NVIDIA Prime
│   │   └── hardware-configuration.nix
│   └── sikt/
│       ├── default.nix       # Work laptop-specific
│       ├── intel-graphics.nix # Intel-only graphics
│       └── hardware-configuration.nix
├── pkgs/                     # Local package definitions
│   ├── chrome-devtools-mcp/  # Chrome DevTools MCP server (from the npm tarball)
│   ├── 9router-search-mcp/   # 9Router web-search MCP wrapper
│   ├── paperclip-mcp/        # Paperclip MCP server (official npm package + lockfile)
│   ├── epic-games-launcher/  # Epic's official Linux launcher (AppImage, hash-pinned)
│   └── waydroid-nvidia/      # Waydroid NVIDIA stack (host + guest + patched waydroid)
├── theming.nix               # Qt/KDE theming (static Catppuccin)
├── curseforge.nix            # CurseForge launcher (auto-updated)
├── curitz.nix                # Curitz CLI for Zino/Sikt
└── fresco.nix                # Modern BOINC manager GUI (Tauri)
```

## Rebuilding

**IMPORTANT**: Always use `nrs` to rebuild. This uses the flake-based configuration.

**Claude never runs `nrs`/`nixos-rebuild` itself.** `nh os switch --ask`
requires an interactive TTY for its confirm prompt, which a non-interactive
tool call doesn't have (`nh` fails with "The input device is not a TTY").
The user always runs the rebuild themselves in their own terminal — after
making config changes, tell them what to run (usually just `nrs`) instead of
invoking it directly.

```bash
nrs                    # Rebuild current host, show diff, confirm, commit & push
nrs --boot             # Same, but only sets the boot generation (reboot to activate)
```

Or manually:
```bash
sudo nixos-rebuild switch --flake .#desktop   # Desktop
sudo nixos-rebuild switch --flake .#laptop    # Laptop
```

The `nrs` script (`nixos-rebuild-flake`):
1. Auto-updates CurseForge version from Arch AUR
2. Runs `nh os switch --ask` with flake (builds, shows diff via nvd, confirms)
3. On success: commits changes with auto-generated message and pushes to git

`--boot` is for changes that shouldn't hit the live system (e.g. when you want
to test a config by rebooting into it): it builds, shows the same diff, and
runs `nh os boot` instead of switch — the running system is untouched until
the next reboot.

**On `desktop`, a change of EAC kernel or NVIDIA module needs `nrs --boot`.**
The cachyos-eac module sets `system.switch.inhibitors`, so a live switch across
kernels is refused. Ordinary changes (same kernel) still take plain `nrs`.

**Automatic cleanup**: `programs.nh.clean` runs weekly, keeping 3 generations and anything from last 3 days.

## Comma - Run Any Program Instantly

Run any program from nixpkgs without installing it:

```bash
, cowsay "hello"       # Runs cowsay without installing
, ncdu /home           # Disk usage analyzer
, python311 script.py  # Specific Python version
```

Also replaces "command not found" - if you type a command that doesn't exist, it tells you which package provides it.

## Setting Up a New Host

### Quick Setup Checklist

1. **Install NixOS** on the new machine
2. **Clone this repo**: `git clone git@github.com:Wiggen94/dotfiles ~/nix-config`
3. **Copy hardware config**:
   ```bash
   mkdir -p ~/nix-config/hosts/<hostname>/
   cp /etc/nixos/hardware-configuration.nix ~/nix-config/hosts/<hostname>/
   ```
4. **Get monitor info** (run in a TTY or basic session):
   ```bash
   hyprctl monitors   # or wlr-randr
   # Note: resolution, refresh rate, output name (e.g., eDP-1, DP-1)
   ```
5. **Configure host in `modules/home/_common.nix`** - add entry to `hostConfig`:
   ```nix
   hostConfig = {
     # ... existing hosts ...
     newhostname = {
       monitor = "monitor=,1920x1080@60,auto,1";  # resolution@refresh,position,scale
       primaryOutput = "eDP-1";                    # output name from hyprctl
       scale = 1.25;                               # 1.0 for large screens, 1.25-1.5 for laptops
       cursorSize = 30;                            # scale accordingly (24 for 1x, 30-36 for HiDPI)
       vrr = false;                                # variable refresh rate
       terminal = "alacritty";                     # alacritty works everywhere
     };
   };
   ```
6. **Create host directory** with `default.nix` (copy from laptop/desktop as template)
7. **Add to `flake.nix`** if needed
8. **First rebuild**: `sudo nixos-rebuild switch --flake .#<hostname>`
9. **Post-install**:
   - Enable SSH agent in 1Password: Settings → Developer → "Use the SSH agent"
   - Set git remote to SSH: `git remote set-url origin git@github.com:Wiggen94/dotfiles.git`

### Scaling Guidelines

| Screen Size | Resolution | Recommended Scale | Cursor Size |
|-------------|------------|-------------------|-------------|
| 32"+ desktop | 5120x1440 | 1.0 | 24 |
| 27" desktop | 2560x1440 | 1.0-1.1 | 24 |
| 15" laptop | 2560x1440 | 1.25-1.5 | 30-36 |
| 14" laptop | 1920x1080 | 1.0-1.1 | 24 |

Scales **below 1.0** (more logical space, everything smaller) are allowed, but
Hyprland quantizes scale to 1/120 and rejects any value whose logical size
isn't a whole number of pixels. On `sikt`'s pair (3440x1440 + 2560x1440) that
leaves only two steps below 1.0: **5/6 (`0.833333`) and 0.8** — the next value
clean on both panels is 2/3. Above 1.0, **1.25, 4/3 and 1.6** are clean on
both. `sikt`'s externals ran 0.8 for a while and it was **too small to read**;
they are back at **1.0** as of 2026-09-10. Keep `GDK_SCALE` integer — it's
floored to ≥1 in `modules/omarchy-hm.nix`, since GTK parses it as an int and a
sub-1 scale would read back as 0.

**omarchy's scale slider overrides `hostConfig`.**
`omarchy-hyprland-monitor-scaling` (the shell's scale slider, `omarchy hyprland
monitor scaling`) now persists per physical monitor to
`~/.local/state/omarchy/monitors/settings`, applied by upstream's
`default/hypr/monitor-settings.lua` (loaded via `default.hypr.toggles` *after*
`hypr/monitors.lua`). So a slider change sticks and wins over the `hostConfig`
scale for that monitor. To go back to `hostConfig`, delete that monitor's line
from the settings file and `hyprctl reload`. History: it used to sed one shared
`omarchy_monitor_scale` in `monitors.lua` for whichever monitor was *focused*,
which rescaled the wrong screen on `sikt` on 2026-09-10; multi-output hosts have
emitted **literal** scales on every line since (`scaleVarUsable`). It also
clamps to `1 <= scale <= 4`, so a sub-1 scale can never round-trip through it.
Its audit log is
`~/.local/state/omarchy/monitor-scaling.log` — check it first when a monitor's
scale changed and nobody knows why.

### Terminal Notes

- **Alacritty**: Works reliably on all GPUs, recommended default

### Laptop-Specific Setup

1. Find GPU bus IDs:
   ```bash
   lspci | grep -E "(VGA|3D)"
   # Example output:
   # 00:02.0 VGA compatible controller: Intel...  -> PCI:0:2:0
   # 01:00.0 3D controller: NVIDIA...             -> PCI:1:0:0
   ```
2. Update `hosts/<hostname>/nvidia-prime.nix` with your bus IDs

### NVIDIA Prime Modes (Laptop)

**Offload mode** (default): Intel by default, NVIDIA on demand
```bash
nvidia-offload <application>   # Run app on NVIDIA GPU
```

**Sync mode**: Always use NVIDIA (better performance, worse battery)
- Edit `hosts/laptop/nvidia-prime.nix`: comment `offload`, uncomment `sync.enable`

## Networking

- **IPv4 preferred over IPv6**: Via gai.conf - prevents slow DNS when IPv6 routes unavailable
- **DNS**: Static upstream 192.168.0.185 (AdGuard Home, **only** nameserver on desktop) served via a local `systemd-resolved` cache. 1.1.1.1 was dropped as fallback: AdGuard Home's rewrite responses (git.gjermund.xyz) lack the EDNS OPT record, so resolved degrades .185 below any full-EDNS0 competitor and stops querying it (split-horizon + ad-blocking die). Single server = no selection to lose; resolved retries .185 with backoff if it's down. The cache fixes slow Steam downloads. Work laptop (`sikt`) uses DHCP/`default` DNS, no resolved.
- **WireGuard**: Enabled with firewall port 51820 (UDP)
- **KDE Connect**: Firewall ports 1714-1764 TCP/UDP open
- **Other open TCP ports**: 3100/3200 (Curari), 3773 (LAN), 5173 (Cerebro dev), 5357 (my-world-dashboard), 8000 (Cerebro API), 9876 (Curari API) — `sikt` clears all of these
- **nm-applet (`sikt` only)**: tray applet + `nm-connection-editor`, run as a user unit (`modules/home/services.nix`). It's there for eduroam, because the omarchy shell's network panel can't handle 802.1x networks
- **Reverse path**: Loose mode for WireGuard compatibility
- **9Router**: `192.168.0.182:20128` on k3s — the default `claude` backend on every host, reached via the Tailscale subnet router (see "9Router" under AI Claude Code Setups)

## Key Bindings (Hyprland)

### Applications
| Keybind | Action |
|---------|--------|
| `Super+T` | Terminal (Alacritty) |
| `Super+B` | Browser (Helium) |
| `Super+E` | File Manager (Nautilus) |
| `Super+A` | App Launcher (omarchy menu) |
| `Super+C` | Calculator (omacalc) |
| `Super+Y` | Dropdown Terminal (pyprland scratchpad) |
| `Super+Shift+Y` | System Monitor scratchpad (btop) |
| `Super+O` | Obsidian |
| `Super+M` | Toggle mirroring laptop screen onto a second monitor (meeting rooms/projectors) |
| `Super+K` | Keybindings reference (omarchy menu) |
| `Super+Escape` | System menu (omarchy) |

### Window Management
| Keybind | Action |
|---------|--------|
| `Super+Q` | Close window |
| `Super+F` | Fullscreen |
| `Super+W` | Toggle floating |
| `Super+J` | Toggle split direction |
| `Super+Tab` | Cycle to next window |
| `Super+Shift+Tab` | Cycle to previous window |
| `Super+Arrows` | Move focus |
| `Super+Shift+Arrows` | Resize focused window |
| `Super+Ctrl+Arrows` | Move window in direction |
| `Super+Mouse1 Drag` | Move window |
| `Super+Mouse2 Drag` | Resize window |

### Workspaces
| Keybind | Action |
|---------|--------|
| `Super+1-9` | Switch workspace |
| `Super+Shift+1-9` | Move window to workspace |
| `Super+S` | Special workspace (scratchpad) |
| `Super+Shift+S` | Move window to special workspace |
| `Super+Mouse Wheel` | Scroll through workspaces |

### Utilities
| Keybind | Action |
|---------|--------|
| `Super+V` | Clipboard history (omarchy) |
| `Super+P` | Screenshot via omasnap (`omarchy-capture-screenshot`: smart select, copies to clipboard, preview with annotate/OCR) |
| `Super+L` | Power menu (omarchy) |
| `Super+N` | Notification history (omarchy shell) |
| `Ctrl+Super+Tab` | Theme switcher (omarchy themes) |
| `Super+Shift+W` | Wallpaper picker (omarchy) |
| `Super+G` | Gaming mode toggle (disables blur/animations/gaps/transparency) |
| `Super+Shift+B` | Toggle omarchy bar |
| `Super+Space` | Omarchy menu |
| `Super+Ctrl+V` | Omarchy clipboard history |
| `Super+Shift+Space` | Switch keyboard layout (no/kvikk) |

### Media Keys
| Keybind | Action |
|---------|--------|
| `XF86AudioRaiseVolume` | Volume up (+5%) with sound feedback |
| `XF86AudioLowerVolume` | Volume down (-5%) with sound feedback |
| `XF86AudioMute` | Mute toggle with sound feedback |
| `XF86AudioMicMute` | Microphone mute toggle |
| `XF86AudioPlay/Pause` | Play/pause |
| `XF86AudioNext/Prev` | Next/previous track |
| `XF86MonBrightnessUp/Down` | Brightness control (laptop) |

## Custom Commands

| Command | Description |
|---------|-------------|
| `nrs` | Rebuild NixOS, commit, and push |
| `waydroid-nvidia-setup` | Provision Waydroid for the NVIDIA stack (root; runs `waydroid init` itself if needed, and must be re-run after a rebuild and after every NVIDIA driver update) |
| `waydroid-nvidia-tweak` | Optional guest tweaks needing a live session (WebView GL, pointer, settings) |
| `waydroid-nvidia-probe` | Bounded Waydroid session + guest/host log capture for debugging |
| `sysinfo` | Beautiful system information dashboard |
| `keybinds` | Show all key bindings with colors |
| `fetch` | Quick system info (fastfetch) |
| `y` | Launch Yazi file manager |
| `shot` | Render a terminal command + output to PNG (copies to clipboard) |
| `wclaude` | Claude Code with your work Anthropic account (own config dir, own login) |
| `claude-direct` | Claude Code straight to Anthropic, bypassing 9Router (escape hatch) |
| `win-vm` | Start the Windows 11 VM and attach Looking Glass (desktop) |
| `outlook` | Open Outlook PWA in Helium |
| `curitz` | Access Zino (requires EduVPN connected) |

## Shell Aliases

### Modern Tool Replacements
| Alias | Replacement |
|-------|-------------|
| `ls` | eza with icons and git |
| `ll` | eza long list with git status |
| `la` | eza all files with git |
| `lt` | eza tree (2 levels) |
| `cat` | bat with syntax highlighting |
| `find` | fd |
| `grep` | ripgrep |
| `du` | dust |
| `df` | duf |
| `top` | htop |
| `ps` | procs |
| `cd` | zoxide (smart directory jumping) |
| `cdi` | zoxide interactive |

### Quick Shortcuts
| Alias | Command |
|-------|---------|
| `v` | nvim |
| `g` | git |
| `gs` | git status |
| `gc` | git commit |
| `gp` | git push |
| `gpl` | git pull |
| `gd` | git diff |
| `ga` | git add |
| `gl` | git log --oneline -10 |
| `dps` | docker ps |
| `nfu` | nix flake update |
| `ncg` | sudo nix-collect-garbage -d |
| `nixconf` | cd ~/nix-config && nvim . |
| `weather` | wttr.in/Trondheim |
| `myip` | Show public IP |
| `ports` | Show listening ports |
| `trace` | Fast traceroute (ICMP, no rDNS, 1 s timeout) |

## Power Menu (omarchy)

`Super+L` opens the omarchy power menu: lock, logout, suspend, hibernate, reboot, shutdown.

## Idle Behavior

Idle-timeout locking is owned by the **omarchy-shell** idle service
(`~/.config/omarchy/shell.json` → `idle.screensaver` / `idle.lock`, seconds;
defaults 150 / 300). It respects Wayland idle inhibitors.

- **2.5 min**: Screensaver
- **5 min**: Lock screen (`omarchy-system-lock`)
- **Never**: Screen off (DPMS disabled due to refresh rate issues)
- **Never**: Auto-suspend disabled

The omarchy lock screen blanks displays (`omarchy-brightness-display off` →
DPMS off) 5s after locking. On `desktop` that `off` is patched to a no-op in
the `omarchy-bin-shadow` (`modules/omarchy-hm.nix`): since the NVIDIA 615
driver, the G9 drops off DisplayPort when DPMS'd off and the reconnect leaves
the session black until several VT switches. `nvidiaPackages.production`
(595.x) would likely fix the root cause; kept on `latest` by choice.

`hypridle` (`modules/omarchy-hm.nix`) no longer has an idle-timeout listener —
it stays only for the sleep hooks (lock before suspend, DPMS restore after).

**Idle inhibition while media plays**: `wayland-pipewire-idle-inhibit` runs as
a user service (`modules/home/services.nix`) and holds a Wayland idle inhibitor
whenever any app plays audio through PipeWire — Zen only raises one for
fullscreen video, so this covers windowed playback. Manual override:
`omarchy toggle idle stay-awake`.

## Notifications (omarchy shell)

The omarchy shell is the notification daemon — popups bottom-right, with a
history panel (last 10 notifications, persisted across restarts).

- **Popups**: Bottom-right corner
- **History panel**: `Super+N` (or the bar's bell indicator)
- **Dismiss one**: `Super+comma`
- **DND**: Bar's DND indicator
- **Theming**: Follows the active omarchy theme

## Hyprland Visual Effects

Rich animations and effects configured in `modules/omarchy-hm.nix` (the
`hm.lua` layer, built from the shared fragments in `modules/home/_common.nix`):

- **Animations**: Smooth bezier curves for window open/close/move, fade, workspace switching
- **Borders**: Animated 3-color gradient (mauve -> pink -> blue, 45deg)
- **Shadows**: Soft drop shadows with 3px vertical offset
- **Blur**: Enabled on windows, popups, and layer surfaces (omarchy menu/shell, notifications)
- **Rounding**: 18px corner radius
- **Opacity**: 98% active, 90% inactive windows

Gaming mode (`Super+G`) disables all effects (incl. transparency) for maximum performance.

### Per-host cost profile

Effects are **not** uniform across hosts. `desktopTuning` / `igpuTuning` in
`modules/home/_common.nix` set blur size+passes, shadow range, and whether the
`borderangle` gradient animation loops; each `hostConfig` entry picks one via
`tuning`. `desktop` (RTX 5070 Ti) gets the full set; `laptop` and `sikt` get
the iGPU profile.

| | desktop | laptop / sikt |
|---|---|---|
| Blur | size 10, passes 4 | size 6, passes 2 |
| Shadow range | 45 | 15 |
| `borderangle` loop | on | **off** |

`borderangle` with `style = "loop"` is the one that matters: it repaints every
window border every frame for the life of the session, so an iGPU never idles
and the battery drains for a spinning gradient. The gradient border is still
there on the laptops, it just doesn't rotate; the `border` leaf still animates
colour on focus change.

`gaming-mode-toggle` generates its restore values from the same `tuning`
entry, so a `Super+G` round-trip no longer re-enables effects (or
`dim_inactive`, which `sikt` sets to false) that the host turns down.

## Laptop / Docking Behavior

Display handling is **omarchy's**, not this config's. `modules/home/_common.nix`
used to autostart its own `monitor-handler` and bind the lid to its own
`lid-handler`; both duplicated omarchy's own machinery and lost to it. They are
gone:

- **Monitor hotplug** — omarchy's autostart runs
  `omarchy-hyprland-monitor-watch` on the same socket2 events. It recovers a
  monitor that came up modeless (the DP/DSC cold-boot race), reconciles
  clamshell state on a 2s poll while docked, and takes flocks so overlapping
  events don't stack. The old `monitor-handler` raced it (two watchers both
  running `hyprctl reload` on `monitoradded`) and on `monitorremoved` moved
  *every* workspace onto an arbitrary survivor, collapsing the whole desktop
  onto one screen when one of two externals was unplugged.
- **Lid** — both lid edges call `omarchy-hyprland-monitor-clamshell`, which
  reads the internal panel's *configured* position and scale back out of
  `monitors.lua`. The old `lid-handler` hardcoded `position = "auto", scale = 1`,
  which on `sikt` discarded the `auto-left` placement on every lid open and
  reshuffled the desktop until omarchy's poll corrected it. The script decides
  from the actual lid state (`omarchy-hw-clamshell`), so both edges can call
  the same thing.
- **Suspend on lid close** is still logind's (`modules/system/power.nix`), and
  `sikt` keeps `HandleLidSwitchDocked = "ignore"`.

### Workspace pinning and per-panel gaps

`hostConfig` carries two more per-host keys, both applied as
`hl.workspace_rule` calls:

- `workspacePins` — workspace → monitor. Without it, which workspace lands on
  which screen after a dock cycle is whatever order the outputs came up in.
  **`sikt` deliberately pins nothing** (`workspacePins = { }`, since
  2026-11-18). Unpinned, each monitor gets the lowest free workspace id as it
  connects (ultrawide 1, Lenovo 2), and an empty workspace opens on the
  focused monitor. The old split (1–5 ultrawide, 6–8 Lenovo, 9 `eDP-1`) made
  the second screen start on 6. Pins, if ever re-added, should be keyed by EDID
  description (connector names flip between boots on that dock).

  The `desc:` strings (still used by `sikt`'s monitor rules) are **make+model
  only, no serial**. Hyprland prefix-matches `desc:`, and the serials once used
  were from a different pair of units than the ones on the desk — so every
  monitor rule was silently matching nothing. Don't re-add serials unless two
  monitors of the same model are ever attached at once.
- `internalPanel` — tighter `gaps_in`/`gaps_out`/`border_size` on the laptop
  panel only, via the `m[eDP-1]` selector. A docked external keeps the roomier
  desktop spacing on the same host, so `sikt` isn't choosing between a cramped
  ultrawide and a wasteful 14" panel.

### monitors.lua is now self-updating

`~/.config/hypr/monitors.lua` is seeded from `hostConfig` and then
user-owned. It used to be written **once** (`if [ ! -e ]`) and never again, so
every later fix to the monitor rules — including `sikt`'s whole `desc:`-keyed
block — never reached a machine that had already been set up. The activation
script in `modules/omarchy-hm.nix` now records what it last seeded
(`~/.local/state/nix-config/monitors.lua.seed`) and refreshes the file while it
still matches; once you (or omarchy's scale slider) edit it, activation says so
and leaves it alone rather than clobbering the edit.

If activation prints that the file differs and isn't ours to rewrite, it
predates seed tracking. To re-seed from `hostConfig`:

```bash
rm ~/.config/hypr/monitors.lua
sudo systemctl restart home-manager-gjermund.service   # NOT nrs — see below
hyprctl reload
```

**Restart the unit, don't `nrs`.** Deleting the file doesn't change the Nix
closure, so `nh os switch` builds the identical system path,
`switch-to-configuration` finds no changed unit to restart, and
`home-manager-gjermund.service` never re-runs — the activation script that
would recreate the file simply doesn't execute. Rebuilding only re-seeds if
some *other* config change happens to land in the same run. (Writing the file
by hand works too, but then no seed is recorded and activation will refuse to
refresh it from then on.)

### Shell text size (shell.toml)

`~/.config/omarchy/shell.toml` (`[font] base-size = 14`; upstream default 12)
is seeded the same way, by `installOmarchyShellToml` in
`modules/omarchy-hm.nix`, seed record at
`~/.local/state/nix-config/omarchy-shell.toml.seed`. It sizes the omarchy
shell's bar, menus and notifications, and the bar height scales with it. A file that
already matches is adopted. Once `omarchy display text size` edits it,
activation leaves it alone. To go back to the Nix value, `rm` it and run
`sudo systemctl restart home-manager-gjermund.service` (not `nrs`, for the
same reason as `monitors.lua` above).

### Touchpad and gestures (laptop hosts only)

Omarchy's `input.lua` already sets `clickfinger_behavior = true` and
`scroll_factor = 0.4`, and `hl.config` merges per key rather than replacing the
`touchpad` table, so those survive `hm.lua`. Added on top, only on hosts with a
lid: `tap_and_drag`, `drag_lock`, `drag_3fg` (three-finger window drag), and
swipe tuning (`workspace_swipe_distance` 300 → 200, `forever`,
`direction_lock`).

| Gesture | Action |
|---------|--------|
| 3 fingers horizontal | Switch workspace |
| 3 fingers vertical | Magic scratchpad (`Super+S`) |
| 4 fingers left / right | Carry window to previous / next workspace (`e-1` / `e+1`) |
| 4 fingers pinch in | Fullscreen toggle (`Super+F`) |

## Installed Applications

### Work
- Teams for Linux
- Slack
- Zoom
- Discord
- ChatGPT Desktop
- Telegram Desktop
- Thunderbird
- Zen (second browser; Helium is the default)
- Helium (Chromium fork, `inputs.helium-browser`) — used by the omarchy webapp launcher (`omarchy-launch-webapp`) and the `outlook` command so PWAs open as real `--app=` windows; Zen has no app mode
- EduVPN client
- Curitz (access Zino via EduVPN)
- Obsidian
- OnlyOffice

### Gaming
- Steam (with Gamescope integration)
- Epic Games Launcher, official Linux build (**desktop only**, for Fortnite — see "Fortnite / Easy Anti-Cheat")
- Lutris (wrapped to prevent glib conflicts)
- CurseForge (auto-updated from AUR)
- Protonup-ng (Proton-GE management)
- RetroArch (with mupen64plus and parallel-n64 cores)
- MPV
- Wine/Winetricks

### Development
- Claude Code (Anthropic), plus a work-account variant (`wclaude`) — see "AI Claude Code Setups" below
- Pi (`earendil-works/pi-coding-agent`) — alternative coding agent CLI, routed through 9Router — see "Pi Agent" below
- VSCode
- Neovim (nixvim with LazyVim-like setup)
- Git, lazygit, gh (GitHub CLI)
- kubectl
- devenv
- Node.js, Go, build tools (cmake, gcc, make)

### 3D Printing
- OrcaSlicer (wrapped with zink for NVIDIA Wayland)

### Distributed Computing & Crypto
- BOINC (client + TUI + Manager)
- Folding@home (**desktop only** — `fah-client` pins the laptop's Prime dGPU awake, blocking D3cold and burning ~12 W idle on battery)
- Gridcoin Research wallet
- Sparrow Bitcoin wallet
- Ledger Live Desktop

### Other
- 1Password (with CLI and Zen/Helium browser integration)
- EDMarketConnector (with SQLAlchemy patch for plugins)
- KDE Connect
- Flatpak (runtime-installed, not declarative): Toontown Rewritten (self-updates via its own remote)

## Work: Curitz/Zino Access

For accessing Zino (hugin.uninett.no), connect EduVPN first, then run curitz:

```bash
curitz                  # Access Zino (requires EduVPN connected)
```

## AI Claude Code Setups

Several Claude Code instances, each with its own config dir so history/settings never mix:

| Command | Backend | Notes |
|---------|---------|-------|
| `claude` | Personal Anthropic **via 9Router** on k3s | Routed: personal subscription → Ollama Cloud → Kiro free, auto-fallback on limits. `claude-direct` bypasses it. See "9Router" below |
| `claude-direct` | Anthropic API (personal account), direct | Strips the 9Router env and runs against `~/.claude`. Escape hatch when k3s is down or the machine is off the LAN + Tailscale |
| `wclaude` | Anthropic API (work account) | Own config dir (`~/.claude-work`); run once and `/login` with the work account — fully isolated credentials, no proxy/API key involved. Strips the 9Router env so work traffic never routes through the personal router |
- `wclaude` needs no API key — it's a plain Anthropic OAuth login (`/login` inside the `~/.claude-work` instance), same as `claude` but a different account.

### 9Router (default `claude` routing)

The default `claude` on all three hosts routes through a self-hosted
[9Router](https://github.com/decolua/9router). The env block below is merged
into `~/.claude/settings.json`'s `env` by `modules/home/claude-settings.nix`
(a HM activation, sops token — never in this repo):

- `ANTHROPIC_BASE_URL` + `ANTHROPIC_AUTH_TOKEN` (from `/run/secrets/9router_api_key`)
- `CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1` — the `/model` picker is
  populated from 9Router's `/v1/models` (47 models: combos + raw providers)
- `ANTHROPIC_MODEL=route-sonnet[1m]` — default session model (the combo)
- `ANTHROPIC_DEFAULT_HAIKU_MODEL=route-sonnet` — classifier fallback leg (same
  combo; no separate fast combo exists any more — see "Fallback chain")
- `permissions.defaultMode = "bypassPermissions"` (in settings.json, NOT a
  shell alias — an alias misses GUI launches and `--print`). Deliberate:
  the auto-mode classifier round-trips through 9Router with the whole
  transcript, and its internal timeout is tighter than any remote model's
  latency when the `cc/` tier 429s — auto-mode Bash blocked in every
  subscription-limit window (2026-09-08). Bypass removes the classifier
  dependency entirely. Consequence: every Bash/edit runs without approval;
  the safety net is reviewing what Claude does. Set `defaultMode` back to
  `"default"` in `~/.claude/settings.json` for normal prompting.

Claude Code applies settings env itself at startup and it beats shell env, so
GUI-launched `claude` is routed too — no interactive shell needed. Only these
keys are merged; the rest of the user's settings.json is preserved.

- **Where it runs:** `docker compose` stack on `k3s` at `/zfs/stacks/9router/`
  (named volume `9router_9router-data` — **not** on `/zfs`, root-squash).
  Port `20128`, reached from every host over the Tailscale subnet router at
  `http://192.168.0.182:20128`. Dashboard password is in that dir's `.env`.
- **Running a locally patched image, not `decolua/9router:latest`** (since
  2026-09-11; **rebuilt onto upstream 0.5.95 on 2026-10-06**, image
  `9router-patched:0.5.95-toolcloak-fix`). Stock 9Router
  has a bug affecting any non-Claude-Code client (found while wiring up
  `pi` — see "Pi Agent"): `cloakClaudeTools()`
  (`open-sse/utils/claudeCloaking.js`) renames every client tool with an
  `_ide` suffix before forwarding to real Anthropic (anti-ban disguise for
  OAuth-subscription traffic) and is supposed to rename it back on the way
  out — but that restore only runs on the SSE *transform* stream
  (`open-sse/utils/stream.js`). A same-format request — any Claude-format
  client hitting a Claude combo, e.g. `route-sonnet` — takes the raw
  byte-for-byte *passthrough* stream instead, and
  `createPassthroughStreamWithLogger` had no `toolNameMap` parameter at
  all, so the cloaked name reached the client unfixed (a tool named `bash`
  came back as `bash_ide`, and pi/curl rejected it as unknown). Claude Code
  itself never hits this: its traffic skips cloaking entirely via an
  earlier, unrelated `isNativePassthrough` check in `chatCore.js`.
  - **Patch**: `decloakPassthroughLine()` does a plain string substitution
    of `"name":"<suffixed>"` → `"name":"<original>"` on each fully
    reassembled SSE line inside the passthrough stream (safe — the
    existing buffer/split-on-`\n` logic already guarantees complete lines
    reach that point).
  - **Patched source**: `/home/gjermund/9router-patched/src/` on `k3s` (a
    checkout of `github.com/decolua/9router` with the patch applied,
    `docker build`-ed right there). The patch itself is kept as a real
    diff at `/home/gjermund/9router-patched/9router-toolcloak.patch` — only
    `open-sse/utils/stream.js` + `open-sse/handlers/chatCore/streamingHandler.js`
    (2 files, ~33 lines). See the comment block at the top of
    `docker-compose.yml` for the prose description.
  - **To update**: `git clone --branch v<newver> https://github.com/decolua/9router`,
    `git apply 9router-toolcloak.patch` (the anchors still hold as of
    0.5.95 — re-check that `createPassthroughStreamWithLogger` still lacks a
    `toolNameMap` param; if upstream has fixed it, delete the patch and
    revert `image:` to `decolua/9router:latest`), then
    `docker build -t 9router-patched:<newver>-toolcloak-fix .`, bump the
    `image:` tag, `docker compose up -d`. **Back the data volume up first**:
    `docker run --rm -v 9router_9router-data:/data -v /tmp:/backup alpine tar czf /backup/9router-data-$(date +%Y%m%d).tgz -C /data .`
  - **Verified working on 0.5.95** (2026-10-06): a streaming Claude-format
    `tool_use` through `route-sonnet` returns the tool's real name
    (`get_weather`, not `get_weather_ide`), so the passthrough decloak still
    does its job across this version jump.
- **Auth:** remote `/v1` calls need a dashboard-issued API key — 9Router only
  skips the check for requests from its own host, so its documented
  `REQUIRE_API_KEY` env var is dead code. The key is the sops secret
  `9router_api_key`, on all three hosts.
- **Fallback chain** (9Router *combos*, configured in its dashboard, **not**
  in this repo): `route-sonnet` is the **only** combo left (as of 2026-10-10) —
  the former `route-sonnet-fast` and `route-opus` combos are gone from the
  dashboard. Its legs lead with `cc/claude-sonnet-5` and fall through to
  Ollama/Kiro. RTK token-saver on by default.
  **The whole `cc/` tier currently 401s** — there is no Claude subscription on
  this account, so every `cc/*` model (`cc/claude-sonnet-5`,
  `cc/claude-opus-5`, `cc/claude-haiku-4-5-*`) fails with
  `OAuth access token has expired` / `authentication_error`. `route-sonnet`
  therefore works *only* through its non-cc fallback legs, and each request
  pays the failed-cc hop first. Don't point anything at a bare `cc/*` model.
  Working non-cc models (tested 2026-10-10): `kr/claude-sonnet-4.5` (~2s, no
  thinking), `kr/claude-haiku-4.5` (~840ms, no thinking), `kr/auto`;
  `ollama/gpt-oss:120b` and `ollama/deepseek-v4.1-flash:cloud` work but emit
  **thinking blocks**; `ollama/qwen3.5` is retired.
- **Bash permission classifier (auto mode):** per Claude Code docs, it runs
  **Claude Sonnet 5 by default** (server-configured override first), and only
  falls back to the session's haiku alias (`ANTHROPIC_DEFAULT_HAIKU_MODEL`)
  when the first classifier request of the session fails (e.g. a 429 routed
  through a `cc/` combo). It receives the **conversation transcript + the
  candidate action** — so classifier calls are big (tens of K tokens in a
  real session), and reads/searches skip it entirely (why `ls`/`echo` pass
  while `curl` blocks). If auto-mode Bash blocks with "route-sonnet is
  temporarily unavailable" (names the session's model, not the
  classifier's), the failure mode to fix is the fallback leg:
  1. Point `ANTHROPIC_DEFAULT_HAIKU_MODEL` at a **single raw** non-cc model —
     `kr/claude-haiku-4.5` (~840ms, no thinking blocks, tested 2026-10-10).
     Never a `cc/`-first combo: with the cc/ tier 401ing, every classifier call
     pays the auth-failure + fallback hop, which exceeds the classifier's
     internal timeout and blocks **all** Bash.
  2. Never an upstream that emits thinking blocks either (`ollama/gpt-oss:120b`,
     `ollama/deepseek-v4.1-flash:cloud`) — uncontrollable thinking stalls the
     classifier the same way.
  3. "Auto mode classifier transcript exceeded context window" is a different
     failure: the session got too long for the classifier; compact or /clear.
- **1M context window:** `ANTHROPIC_MODEL` carries a `[1m]` suffix
  (`route-sonnet[1m]`). Claude Code infers context-window size from the
  model-name string itself, so a combo name with no `[1m]` silently caps at
  200k even though the underlying `cc/claude-sonnet-5` supports 1M. Claude
  Code strips the suffix before the request reaches 9Router — it's a
  client-side flag, not a combo name, so it needs no dashboard change.
  Caveat: if a call falls back past the `cc/` tier to `ollama/*` or
  `kr/claude-*`, those legs may not honor the full window.
- **Hermes HARD tier also routes through 9Router:** on k3s,
  `~/hermes-routing/litellm/config.yaml` points its `hard` model at
  `openai/route-sonnet` on 9Router (key `NINEROUTER_API_KEY` in that stack's
  `.env`), with `hard-direct` (DeepSeek) as litellm-level fallback when
  9Router itself is unreachable. EASY tier stays on the cheap Ollama models.
- **Reconfigure providers/combos:** dashboard at `http://192.168.0.182:20128`
  (state lives in the named volume).
- **Update the stack:** no longer a plain `docker compose pull` — that would
  silently revert to the buggy stock image (see the tool-cloaking patch
  above). Rebuild from a fresh upstream clone with the patch re-applied,
  bump the image tag, then `docker compose up -d`.
- **Web search:** the built-in `WebSearch`/`WebFetch` tools cannot work through
  this router (they need real Anthropic to execute the search server-side) and
  are denied; a `nine-router-search` MCP server replaces them — see
  "Web Search (9Router MCP server)" below. The `search-combo` those tools use
  leads with `ollama-search` and falls back to `brave-search` (whose free plan is
  1 query/sec, so it 429s under any real use — it is only a fallback leg).
- `claude-direct` passes a `--settings` JSON that overrides the routing keys
  back to plain Anthropic (unsetting shell env is not enough — settings env
  wins), so it still works as the escape hatch. `wclaude` runs with its own
  `CLAUDE_CONFIG_DIR` and never sees the block.

Design/spec: `docs/superpowers/specs/2026-09-08-9router-claude-routing-design.md`

## Pi Agent

[Pi](https://github.com/earendil-works/pi) (`pi` CLI) is a second interactive
coding agent, independent of Claude Code, that supports arbitrary providers.

- **Install**: `npm install -g --ignore-scripts @earendil-works/pi-coding-agent`
  — run manually, **not** Nix-managed (no nixpkgs entry; pi has its own
  `pi update --self`). Installs under `~/.npm-global` (that prefix comes from
  a pre-existing `~/.npmrc`, not tracked by this repo). `~/.npm-global/bin` is
  added to `PATH` in `modules/system/shell.nix`'s `promptInit`.
- **9Router wiring**: `modules/home/pi-settings.nix` writes
  `~/.pi/agent/models.json` (Nix-managed) registering a `9router` provider —
  `api = "anthropic-messages"`, `baseUrl` the same
  `http://192.168.0.182:20128/v1` Claude Code uses, registering the single
  `route-sonnet` combo from "9Router" above (the former `route-sonnet-fast` /
  `route-opus` combos no longer exist). `apiKey` uses pi's `!command` value syntax
  (`!cat /run/secrets/9router_api_key`) so the sops secret is read at request
  time and never copied into any file. `authHeader = true` forces
  `Authorization: Bearer <key>` — pi's default for `anthropic-messages` is
  the native Anthropic `x-api-key` header, which 9Router's dashboard-issued
  key does not accept; Bearer is what Claude Code's `ANTHROPIC_AUTH_TOKEN`
  already sends it. Verified 2026-09-11 with `pi -p "..." --provider 9router
  --model route-sonnet` against the live router.

## MCP Servers (declarative)

`modules/home/claude-mcp.nix` declares user-scope MCP servers for **both**
Claude Code instances, on every host. Add a server by adding an entry to
`claudeMcpServers` — it lands in `~/.claude.json` (`claude`) and
`~/.claude-work/.claude.json` (`wclaude`) at activation. Never use
`claude mcp add`; that only reaches one instance and is invisible to Nix.

Why an activation and not `home.file`: `.claude.json` is Claude Code's own
file — it rewrites it constantly (`oauthAccount`, project history, …). The
merge touches only the `mcpServers` keys it owns and preserves everything
else. Names written last generation are recorded in
`~/.local/state/nix-config/claude-mcp.json`; a name dropped from
`claudeMcpServers` is deleted on the next activation, while servers you added
by hand are never touched.

Declared servers:

| Name | What | Notes |
|------|------|-------|
| `codegraph` | code knowledge graph | nixpkgs `codegraph`; also on `PATH` for `codegraph init`/`sync` |
| `chrome-devtools` | browser for web dev: console, network, perf traces, screenshots | `pkgs/chrome-devtools-mcp`; attaches to headless Helium on 9222 — see "Browser for Web Development" |
| `mcp-nixos` | NixOS/HM option + package lookup | nixpkgs `mcp-nixos`; fully local, no network |
| `github` | GitHub API (issues, PRs, actions) | read-only; auth via the `github-mcp-server-auth` wrapper below |
| `pdfcraft`, `wordcraft`, `gridcraft`, `figcraft`, `deckcraft` | ArtCraft apps (`<app>-cli mcp`) | from `programs.craftapps.mcp.servers`, registered in `modules/system/craftapps.nix`; enabling another app there adds its server |
| `paperclip` | Paperclip agent-orchestration dashboard | official `@paperclipai/mcp-server` (`pkgs/paperclip-mcp`); `claude` only — see "Paperclip" |
| `gitea` | Gitea repos/issues/PRs on git.gjermund.xyz | nixpkgs `gitea-mcp-server` via the `gitea-mcp-auth` wrapper; `claude` only |

**Codegraph startup** — `modules/home/claude-codegraph.nix` installs the
shared exploration instructions and merges a startup hook into both Claude
profiles and `~/.codex/hooks.json`. The hook runs in the background under a
per-repo lock. It initializes missing indexes and runs `codegraph index` when
`codegraph status --json` recommends rebuilding and no rebuild is active.
It skips non-repos, `$HOME` and repos over 20,000 tracked files. Logs live in
`~/.local/state/codegraph-auto-init/`. Codex may ask for trust when the hook
command first changes to `~/.local/bin/codegraph-auto-init`.

The `chrome-devtools` entry is the browser for **web development**, as opposed
to web reading (the `nine-router-search` server below covers finding pages, and
`lightpanda` was dropped from this config on 2026-10-10 — it has no rendering
engine at all, so it cannot screenshot, read a console, or profile anything).
It attaches to a headless Helium rather than launching a browser, which is a
deliberate constraint, not a preference — see "Browser for Web Development".

The `github` entry points `command` at `pkgs.github-mcp-server-auth` (an
overlay in `modules/system/nix.nix`), not the raw binary: the server only takes
its token via `GITHUB_PERSONAL_ACCESS_TOKEN` (no `--token` flag, and it does not
read gh's config). The wrapper sources the token from `gh auth token`, so gh's
own credential store (`gh auth login`) is the single source — no separate sops
secret to duplicate. Pass `--read-only` to drop write tools; widen the args
(`--toolsets` / `--tools`) if you want PR-writing.

- **Required the 9Router tool-cloaking fix above to actually work.** Before
  that fix, every tool call from pi (or any non-Claude-Code client) through
  `route-sonnet` came back with its name corrupted (`bash` → `bash_ide`,
  etc.), which pi's tool registry rejected as unknown — pi could chat but
  never use `bash`/`edit`/`write`. Root-caused and patched into 9Router
  itself (see "AI Claude Code Setups" → 9Router's tool-cloaking bullet)
  rather than worked around client-side, since the same bug would have hit
  every future non-Claude-Code client, not just pi.
- **`~/.pi/agent/settings.json` is intentionally left alone** — unlike
  `models.json`, pi writes to it itself (`/model` → Ctrl+S saves
  `defaultProvider`/`defaultModel`), so a Nix-managed copy would fight that
  the same way `monitors.lua` used to (see "monitors.lua is now
  self-updating"). Run `pi`, `/model`, pick a `9router/route-*` model, Ctrl+S.

### Codex MCP servers (`modules/home/codex-mcp.nix`)

Codex (npm-installed, `~/.npm-global`) gets its MCP servers from
`codexMcpServers`, merged into `~/.codex/config.toml` at activation with
tomlkit — same ownership model as `claudeMcpServers`: only declared
`[mcp_servers.<name>]` tables are written, names dropped from the option are
removed (state in `~/.local/state/nix-config/codex-mcp.json`), hand-added
servers are left alone.

- `codegraph` uses the same Nix package and startup hook as Claude Code.
- `ha-mcp` — [HA-MCP](https://github.com/homeassistant-ai/ha-mcp) 9.5.0,
  running **in-process in Home Assistant** via the `ha_mcp_tools` integration
  (`webhook_auth = ha_auth`), 77 tools. Bridged to stdio by `mcp-proxy` via
  the `ha-mcp-auth` overlay wrapper, connecting to
  `https://ha.gjermund.xyz/api/webhook/<id>`. The URL (whose webhook id is a
  secret) comes from the sops secret `ha_mcp_url`, and the bearer from
  `homeassistant_token`, passed as `API_ACCESS_TOKEN`. HA also offers a direct
  `http://192.168.0.34:9584/private_<id>` URL, which is unused: it is plain
  HTTP and has no token. HA's built-in MCP Server (`/api/mcp`) is no longer
  installed (it returns 404). Get the connect URLs from *Devices & services →
  HA-MCP Server → Configure*.

## Paperclip (agent orchestration)

[Paperclip](https://github.com/paperclipai/paperclip) — the dashboard for
running a team of agents as tasks/org-chart/budgets. Installed 2026-12-06 as a
**local, loopback-only instance**:

| What | Where |
|------|-------|
| CLI | `~/.local/bin/paperclipai` — managed install, payloads in `~/.paperclip/cli` (`npx paperclipai install`, `paperclipai update [--rollback]`) |
| Instance | `~/.paperclip/instances/default/` (config, embedded Postgres on 54329, logs, secrets) |
| Dashboard | <http://127.0.0.1:3100> |
| Service | `systemctl --user status paperclipai` (installed by `onboard --install-service`) |

It is **not** Nix-managed — do not add it to `environment.systemPackages`.
Paperclip is a Node app that rewrites its own config and data constantly (the
same reason `monitors.lua` and `.claude.json` are activations, not
`home.file`). Rebuild-safe parts *are* Nix-managed: the MCP server package and
its wrapper (below).

### Mode: `local_trusted`, loopback

- **No login**: the board operator is implicitly trusted. Agent processes are
  excluded from that trust (Paperclip checks the requesting process on Linux),
  so agents use their own run credentials.
- **Assistant MCP (`/mcp/paperclip`) is NOT mounted.** That endpoint builds
  its OAuth resource URL from `PAPERCLIP_PUBLIC_URL` and requires HTTPS (or
  loopback HTTP *for an OAuth issuer*); with neither set,
  `publicMcpConfig()` returns null and the route 404s. The `mcp setup`
  instructions in the UI therefore do not apply to this install. Use the
  official stdio server instead — that is what the `paperclip` MCP entry does.
- To make the instance reachable elsewhere later, switch to
  `authenticated` + `private` (`paperclipai configure`), bind `tailnet`/`lan`,
  allowlist the hostname (`paperclipai allowed-hostname`), and set
  `PAPERCLIP_PUBLIC_URL` to an HTTPS origin. `local_trusted` must not be
  exposed on a network.

### The `paperclip` MCP server (`claude` only)

`pkgs/paperclip-mcp` builds the official npm package
`@paperclipai/mcp-server` (lockfile next to it; `dist/` is prebuilt in the
tarball). The `paperclip-mcp` overlay in `modules/system/nix.nix` wraps it to
export `PAPERCLIP_API_URL=http://127.0.0.1:3100` and to read the board API
token from **`~/.local/state/paperclip/api-token`** — a runtime file, not a
sops secret, because it is minted by the CLI, not by this repo. If the file is
missing the server fails with its own "Missing PAPERCLIP_API_KEY", which is
the intended behavior (and means you deleted the token).

Mint/rotate the token with:

```sh
paperclipai token board create --name nix-claude-mcp --never-expires --json \
  | python3 -c 'import json,sys;print(json.load(sys.stdin)["key"]["token"],end="")' \
  > ~/.local/state/paperclip/api-token
chmod 600 ~/.local/state/paperclip/api-token
```

Then restart Claude Code. `PAPERCLIP_COMPANY_ID` in `modules/home/claude-mcp.nix`
is the local instance's single company ID — it saves passing `companyId` to
every tool. If the company is recreated, update that constant.

Note the stdio server's tool names differ from the hosted OAuth endpoint's:
they are `paperclipListIssues` / `paperclipGetIssue` / `paperclipCreateIssue`
(REST-API-shaped, ~44 tools), **not** the 38 `paperclip_*` tools the docs
describe. There is no `paperclip_connection`; use `paperclipListProjects` or
`paperclipListAgents` to confirm what is wired.

### Agents on `claude_local` → 9Router

The local agent's Claude Code must reach the 9Router combo, since there is no
Anthropic subscription behind this instance. Two ways to supply it:

1. **Adapter env (used here).** `adapterConfig.env` with
   `ANTHROPIC_BASE_URL`, `ANTHROPIC_MODEL`, and an `ANTHROPIC_AUTH_TOKEN`
   **secret ref** to the company secret `9router_api_key` (created via
   `paperclipai secrets create --value-env …`). The value lives in Paperclip's
   `local_encrypted` store, never in agent config.
2. **AI connection.** `POST /api/companies/<id>/ai-connections` with
   `routing.kind = "gateway"`. **This cannot express 9Router today**: gateway
   URLs must be HTTPS, and 9Router is plain HTTP on `192.168.0.182:20128`
   (the `9router.gjermund.xyz` name resolves there but nothing serves TLS).
   The instance rejects it with "Enter an HTTPS base URL…". Once 9Router has
   TLS in front (or the endpoint moves behind an HTTPS reverse proxy), the
   connection form also gives per-agent model pickers and usage tracking.

The agent was created with `runner: "legacy"` + `engine: "cli"`, i.e. the
classic Claude CLI adapter rather than Paperclip Runner/ACP. ACP's bundled
`claude-agent-acp` is not on `PATH` under the systemd unit, and the CLI lane
also picks up the host's `~/.local/bin/claude` directly. `effort: "high"`,
`dangerouslySkipPermissions: true` (required in headless `--print` mode).

### Gitea as the repo host

Projects bind repositories through
`POST /api/projects/<id>/workspaces` with `sourceType: "git_repo"` and a
`repoUrl` — **any HTTP(S) git URL works**, so gitea needs no connector of its
own. Two things had to be true for the clone to succeed:

1. **The repo must exist.** The first smoke test pointed at
   `git.gjermund.xyz/gjermund/nix-config`, which does not (nix-config's remote
   is `github.com/Wiggen94/dotfiles`). Paperclip reports the whole git clone
   error on the issue, so read it rather than guessing.
2. **git must be able to authenticate non-interactively.**
   `programs.git.settings.credential."https://git.gjermund.xyz".helper` is a
   scoped inline helper that prints `username=oauth2` and the token from
   `/run/secrets/gitea_token` (the `gitea_token` sops secret). Paperclip's
   workspace provider shells out to `git clone` as this user, so it inherits
   this config. Without it, a private repo fails with `Repository not found`.

The helper is scoped to that host on purpose: GitHub keeps its `gh auth
git-credential` helper and SSH, and nothing else changes. Gitea wants the
literal username `oauth2` with a personal access token as the password.

### The `gitea` MCP server (`claude` only)

nixpkgs `gitea-mcp-server`, stdio, host `https://git.gjermund.xyz`. The
`gitea-mcp-auth` overlay wrapper exports `GITEA_ACCESS_TOKEN_FILE` =
`/run/secrets/gitea_token` (sops), so the token stays out of `.claude.json`.
If the secret is missing the server starts unauthenticated and sees only public
repos — a clearer failure than a wrapper error. Token minted in Gitea:
*Settings → Applications → Generate New Token*; it is the same token the git
credential helper uses.

## Web Search (9Router MCP server)

Claude Code's built-in **`WebSearch` and `WebFetch` do not work on the routed
`claude`** and never will — they are denied, not broken-but-fixable.

Both ask *Anthropic* to run the search server-side and return
`web_search_tool_result` blocks. That only happens when the request is actually
served by Anthropic. Here every request goes through 9Router, whose `cc/` tier
401s (no Claude subscription on this account, see "Fallback chain"), so requests
land on `ollama/deepseek-v4.1-flash` — which *accepts* the `web_search_20250305`
tool declaration but cannot execute it. Verified 2026-10-10: the model returns
`tool_use` with `input: {}` and `stop_reason: "tool_use"` — no query, no results.
No amount of config fixes this; it is a backend capability, not a setting.

The replacement is a stdio MCP server, `nine-router-search`, exposing a
`web_search` tool backed by `POST /v1/search`:

- **Script**: `modules/home/mcp/9router-search-server.py` (no dependencies,
  newline-delimited JSON-RPC on stdio).
- **Package**: `pkgs/9router-search-mcp/` — wrapped with an absolute `python3`,
  because Claude Code spawns MCP servers itself and they must not depend on the
  login shell's PATH. Overlaid in `modules/system/nix.nix` like the other
  local MCP servers.
- **Registered** in `modules/home/claude-mcp.nix` via the `claudeMcpServers`
  option.
- Searches `search-combo`, which leads with `ollama-search` (reuses the Ollama
  Cloud chat key — no key of its own) and falls back to `brave-search`. Results
  carry **full page text**, not snippets, so the search response often answers
  the question without a separate fetch.
- The bearer key is read by the server from `/run/secrets/9router_api_key` at
  call time, never passed through MCP `env` — see "Secrets" below.

### `claude`-only, on purpose

Two independent reasons the server must not reach `wclaude`, and both are
enforced:

1. `wclaude` unsets `ANTHROPIC_BASE_URL` precisely so work traffic never touches
   the personal 9Router. The server would point back at it.
2. `wclaude` talks to real Anthropic, **where `WebSearch` works**. Denying it
   there would remove a working tool.

`claudeMcpServers` gained a `configDirs` option for this (`null` = every
instance, the default). `nine-router-search` sets `configDirs = [ "$HOME" ]`,
so it lands in `~/.claude.json` and never in `~/.claude-work/.claude.json`. The
deny rules live in `modules/home/claude-settings.nix`, which only ever writes
`~/.claude/settings.json` — so wclaude is untouched by both halves.

### Denying the built-ins

`permissions.deny = ["WebSearch", "WebFetch"]` in `~/.claude/settings.json`
(merged by `modules/home/claude-settings.nix`). Bare tool names, which per the
Claude Code docs *remove the tool from context* rather than merely blocking the
call — so the model is never offered a tool that cannot work, and the
definitions stop costing tokens. Deny rules are honoured **in every permission
mode, including `bypassPermissions`**, which is what makes this work alongside
`defaultMode = "bypassPermissions"` in the same file.

### Capability gap: no web fetch

`web_fetch` is deliberately **not** implemented. 9Router's fetch side has no
working provider on this box — `firecrawl` and `jina-reader` report `No
credentials for provider`, and `ollama` returns `502 empty or invalid web fetch
response`; `fetch-combo` does not exist. Shipping a tool that always errors is
worse than not having it. Search results already include page text, which covers
most cases; for a specific URL, `curl` it.

## Browser for Web Development

`chrome-devtools-mcp` (`pkgs/chrome-devtools-mcp`, from the **published npm
tarball** — the GitHub source build fails, see below) gives the agent Chrome's
own DevTools surface: console messages with source-mapped stacks, network
requests, performance traces and Core Web Vitals, the post-hydration DOM, and
real screenshots. This is the web-*development* half; for reading pages, use the
`nine-router-search` results or `curl`.

### The server launches a browser per session

It starts headless Chromium itself and tears it down when the server exits, so
**there is no resident cost** — nothing runs until a browser tool is called, and
nothing is left behind after (verified 2026-10-10: 0 processes post-exit).
`--isolated` gives each session a throwaway profile, so sessions never share
cookies or contend over a profile lock.

That replaced an earlier design which attached to a long-lived headless Helium
daemon. It worked, but 354 MB PSS sat resident on every host whether used or not
— unacceptable on the battery laptops — so the daemon is gone.

### `pkgs.chromium.override { }`, not plain `pkgs.chromium`

This config stubs `pkgs.chromium` out with a script that exits 1
(`modules/omarchy.nix`). The stub carries `override` forwarding **precisely so
derivations that build from chromium keep working**, and calling it steps past
the stub to the real Chromium 154. Passing bare `pkgs.chromium` would hand the
server a script that exits 1 and every launch would fail with
`Browser was not found at the configured executablePath`. That path is correct
in the evaluated config — after a change to the stub, check it:

```bash
nix eval --json .#nixosConfigurations.desktop.config.home-manager.users.gjermund.claudeMcpServers.chrome-devtools.args
# the executablePath must point at chromium-15x.y.z, never at a bare -chromium store path
```

### Don't hand-launch Helium as the browser

Helium's *wrapper* rejects any command-line URL in headless
(`Multiple targets are not supported in headless mode`,
`chrome/app/chrome_main.cc:204`) — and the MCP server always navigates with one,
so `--executablePath <helium>` fails with
`Protocol error (Target.setDiscoverTargets): Target closed`. This is the
wrapper's doing, not Chromium's: Helium's raw binary at
`<helium>/opt/helium/helium` starts fine with a URL, so the failure is easy to
misattribute to the profile or to extensions. Plain `pkgs.chromium` has no such
problem, which is why it is the executable used.

### Two telemetry switches are off

`--no-usage-statistics` (Google collects invocation stats by default) and
`--no-performance-crux` (performance traces would otherwise send URLs to the
CrUX API).

`--no-page-id-routing` is also passed: upstream defaults it **on**, which makes
every page-scoped tool demand a `pageId` resolved through a `roots/list`
round-trip. Off is the plain single-page flow an agent session wants.

### Why the npm tarball, not the GitHub source

The repo's `npm run build` (`tsc`) needs
`third_party/devtools-frontend/front_end/third_party/acorn/package/dist/acorn.mjs`,
which lives in a git submodule absent from the tag archive — the source build
dies with `TS6053: File ... not found`. The npm tarball instead ships
`out/Default/gen/` already compiled (it was `build/` up to 1.10.x), with
puppeteer and the MCP SDK bundled into `out/Default/gen/src/third_party/` and
**no runtime `dependencies` at all**, so nothing installs at build time. To
bump, change `version` and refresh `hash` from
`https://registry.npmjs.org/chrome-devtools-mcp/-/chrome-devtools-mcp-<ver>.tgz`,
then check the tarball's `package.json` `bin` paths still match the
`makeWrapper` lines — the compiled tree has moved before.

## Secrets (sops-nix)

All three hosts (`modules/secrets.nix`, imported per-host in `flake.nix`):
`secrets/secrets.yaml` is sops-encrypted and decrypted at activation. Each
host has its own age key at `~/.ssh/age-key.txt`; the public keys are listed
in `.sops.yaml`. After adding a host's key there, run
`sops updatekeys secrets/secrets.yaml`. Edit secrets with `sops secrets/secrets.yaml`
from the repo root.

- `9router_api_key` — bearer token for the routed `claude`; on every host.
- `gitea_token` — Gitea personal access token for `git.gjermund.xyz`. Read by
  the `gitea-mcp-auth` MCP wrapper and by the git credential helper
  (`programs.git.settings` → `https://git.gjermund.xyz`), which is what lets
  Paperclip clone private repos from the instance. Mint at
  *Settings → Applications → Generate New Token*.
- `homeassistant_token`, `ha_mcp_url` — Home Assistant long-lived access
  token and HA-MCP connect URL, read by the `ha-mcp-auth` wrapper (Codex MCP).
  Mint the token in HA: *Profile → Security → Long-lived access tokens*. Both
  live in their own file, `secrets/homeassistant.yaml` (edit with
  `sops secrets/homeassistant.yaml`).
- `ritz_tcl` → `~/.ritz.tcl` (curitz Zino config) — **desktop only**
  (`lib.optionalAttrs (hostName == "desktop")`).

## Windows VM (desktop)

`modules/system/vm-passthrough.nix`: the Intel iGPU (UHD 770) is passed through to a Windows 11 VM via VFIO, viewed with Looking Glass. `win-vm` starts the VM and attaches the client. Design: `docs/superpowers/specs/2026-08-11-windows-vm-gpu-passthrough-design.md`.

## Fortnite / Easy Anti-Cheat (desktop)

**Experimental, set up 2026-12-05.** Fortnite's Linux beta (2026-12-02) runs the
Windows game on Proton behind **EAC Linux v2**, which only allows play when the
whole boot chain is signed by a key on Epic's list, with Secure Boot really
enforcing, measured into the TPM, and the kernel locked down. NixOS has no key
on that list, so `desktop` boots **CachyOS's prebuilt, CachyOS-signed binaries**
instead of a NixOS-built kernel. Config: `hosts/desktop/eac.nix`.

### What runs

- **Kernel**: `linux-cachyos-eac` (7.3.5-2 at setup), unmodified, from flake
  input `cachyos-kernel` = `github:xddxdd/nix-cachyos-kernel` (modules
  `cachyos-eac` + `epic-eac`, `overlays.default` so it builds against *our*
  nixpkgs). Never re-sign, patch or rebuild it — the signature is the point.
- **Bootloader**: CachyOS-signed systemd-boot 262.2, swapped into our systemd
  package (`systemd-with-signed-bootloader`). It is the *only* bootloader on
  the ESP (`EFI/systemd/` and `EFI/BOOT/BOOTX64.EFI`).
- **NVIDIA**: CachyOS's signed `nvidia-open` module, with nixpkgs userspace at
  the exact same version (620.73.04 at setup). `nvidia.nix`'s `.latest`
  resolves to it through the EAC package set; upstream asserts the match, and
  the build fails if our nixpkgs has no userspace at that version.
- **Kernel cmdline** (appended last): `lockdown=integrity`,
  `lsm=landlock,lockdown,yama,integrity,bpf`, `iommu.passthrough=0`
  (overrides vm-passthrough's `iommu=pt`), `module.sig_enforce=1`,
  `sysctl.kernel.kexec_load_disabled=1`. `integrity` never shows in
  `/sys/kernel/security/lsm`: this kernel has no IMA/EVM, same as on CachyOS.
- **`cpupower` override** in `eac.nix`: upstream's EAC package set tries to
  build `cpupower` from kernel source the binary package doesn't ship; taken
  from `linuxPackages_latest` instead (`powerManagement.cpuFreqGovernor` needs it).
- **Epic Games Launcher**: `pkgs/epic-games-launcher/` (official AppImage,
  hash-pinned, `appimageTools.wrapType2`, plus `gnutls` in the env because
  GE-Proton dlopens the host's `libgnutls.so.30` for Wine's TLS). It runs
  Fortnite on its own GE-Proton (`~/.local/share/com.epicgames.eglv2/compat/`),
  not Steam's runtime. Its FHS env **must share the host
  `/tmp`** (`privateTmp = false`, wrapType2's default): EAC's first-launch
  installer unpacks to `/tmp` inside the sandbox and runs via `systemd-run`
  outside it, so a private `/tmp` fails with "service installation failed with
  203". Bump instructions are in the file.
- **EAC service**: installed by Epic's own installer on first game launch
  (one polkit prompt). `epic-eac` only provides nix-ld, pkexec and the
  `/usr/local/bin` + `/usr/lib/systemd/system/sockets.target.d` directories.
  Before that first launch, `easyanticheat_eos.socket` does not exist.
- Fortnite itself lives at `~/games/Fortnite` (Windows build; the launcher
  patched an existing install in place).

### What it costs

- No Waydroid (no binder in this kernel), no hibernation, no kexec, no
  unsigned/out-of-tree kernel modules.
- Kernel and NVIDIA move only when CachyOS ships and upstream bumps them
  (`nix flake update cachyos-kernel`), and then need `nrs --boot`.

### Firmware (MSI PRO B760-P WIFI DDR4, BIOS 1.J0) — done by hand, not in Nix

- The **CachyOS EAC CA** (`cachyos-eac-ca.der`, SHA-256 fingerprint
  `2DEC…36AD`, RSA-4096, also copied to `/boot/cachyos-eac-ca.der`) is in the
  Secure Boot `db`, next to MSI's and Microsoft's keys; PK/KEK are MSI's. No
  owner keys, no sbctl, no lanzaboote. **Fortnite reached the lobby with this
  on 2026-12-05.**
- **How it got there, and the trap:** BIOS Secure Boot key management →
  *Restore Factory Keys*, then *Authorized Signatures (db)* → **Append** →
  `cachyos-eac-ca.der` → file type **Public Key Certificate**. A first attempt
  ended up enrolling the CA's *leaf* `CN=CachyOS EAC Signing 2026 A`
  (RSA-2048, `7454…DB81`) instead — e.g. via "Enroll EFI Image" on the signed
  bootloader. The firmware then logs the leaf as the boot authority, and EAC
  refuses with "This game only recognizes the Secure Boot keys of supported
  Linux distributions". With the leaf in `db`, appending the CA alone isn't
  enough (the firmware keeps matching the leaf), hence the factory reset first.
  Check what's enrolled (no root needed):
  `cat /sys/firmware/efi/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f | tail -c +5 > db.esl && nix shell nixpkgs#efitools -c sig-list-to-certs db.esl cert`,
  then `openssl x509 -inform DER -in cert-N.der -noout -subject -issuer` —
  the CachyOS entry must be issued by *itself*.
- **The board shipped with Secure Boot "enabled" but not enforcing**: it ran
  unsigned systemd-boot and kernels, and the TPM log had zero
  `EV_EFI_VARIABLE_AUTHORITY` events. Enforcement was switched on in the BIOS
  Secure Boot menu (on this board it is *not* under Settings → Security or
  Windows OS Configuration; newer MSI firmware calls it *Secure Boot Preset →
  Maximum Security*, older *Image Execution Policy → Deny Execute*).
- **Consequence**: anything unsigned no longer boots — including older NixOS
  generations from before 2026-12-05 (7.3.6). Escape hatch: put the BIOS
  enforcement setting back.
- A BIOS update resets settings: re-check VT-d, the iGPU (VFIO), XMP, and
  whether enforcement survived (run the check below).

### Checking it

```bash
uname -r                                  # 7.3.5-2-cachyos-eac (or newer -cachyos-eac)
cat /sys/kernel/security/lockdown         # none [integrity] confidentiality
cat /sys/module/module/parameters/sig_enforce   # Y
# firmware really verifying? must be >= 1 (0 = Secure Boot not enforcing)
sudo nix shell nixpkgs#tpm2-tools -c tpm2_eventlog \
  /sys/kernel/security/tpm0/binary_bios_measurements | grep -c EV_EFI_VARIABLE_AUTHORITY
systemctl status easyanticheat_eos.socket  # exists after the first game launch
```

**Bootloader gotcha:** after a change to the signed systemd-boot that keeps the
same version number, NixOS's installer reports it "already current" and leaves
the old binary on the ESP. Force it with
`sudo NIXOS_INSTALL_BOOTLOADER=1 /nix/var/nix/profiles/system/bin/switch-to-configuration boot`,
then check it with `sbverify --cert <ca>.crt /boot/EFI/systemd/systemd-bootx64.efi`
(`nix shell nixpkgs#sbsigntool`; `sbverify` wants the PEM `.crt` from
`pkgs.cachyosKernels.cachyos-eac-signing-key`, not the `.der` on the ESP).

**To undo:** drop `./hosts/desktop/eac.nix` from `flake.nix`, re-import
`waydroid.nix` in `hosts/desktop/default.nix`, put BIOS enforcement back to
off *before* rebooting into the new (unsigned) generation, then `nrs --boot`.

## Theming

### Theme System

Omarchy's theme system (25 themes), switched with `Ctrl+Super+Tab`
(omarchy-theme-menu). Default: **catppuccin**. Light-theme detection is
disabled on all hosts.

| Theme | Description |
|-------|-------------|
| **catppuccin** | Default - warm dark with mauve accent |
| **tokyo-night** | Inspired by Tokyo nights |
| **nord** | Arctic blue palette |
| **gruvbox** | Retro warm colors |
| **rose-pine** | Elegant dark rose |
| **everforest** | Comfortable green tones |
| **kanagawa** | Inspired by Katsushika Hokusai |
| ... | (25 total — `omarchy theme list`) |

### What Gets Themed

`omarchy-theme-set` regenerates config for:
- Hyprland (borders, shadows, background colors)
- Alacritty (colors)
- Starship (prompt colors)
- GTK (Adwaita:dark base; color-scheme + Yaru icon theme via dconf)
- Login screen (omarchy's greetd + Quickshell greeter, colors via `omarchy-theme-set-splash`)

Active theme state: `~/.local/state/omarchy/current/theme/`

### Other Theming

| Component | Source |
|-----------|--------|
| Qt/KDE apps | `theming.nix` (static Catppuccin kdeglobals) |
| GTK apps | Adwaita:dark + per-theme dconf (omarchy) |
| Login screen | Omarchy greetd greeter (follows the theme) |
| Plymouth | Catppuccin Mocha boot splash |
| Neovim | Catppuccin via nixvim |
| VSCode | Catppuccin extension |
| btop | omarchy's btop config + theme |
| lazygit | Static Catppuccin theme config |
| fzf | FZF_DEFAULT_OPTS colors |
| Cursor | Bibata-Modern-Ice (24px) |
| Icons | Yaru (follows the active theme) |

## NVIDIA Troubleshooting

### Desktop (standalone NVIDIA)
- **Cursor issues**: Add `cursor { no_hardware_cursors = true; }` to the Hyprland settings in `modules/omarchy-hm.nix` (the hm.lua port)
- **Browser crashes**: Comment out `GBM_BACKEND` in `hosts/desktop/nvidia.nix`
- **Discord/Zoom screenshare**: Comment out `__GLX_VENDOR_LIBRARY_NAME` in `hosts/desktop/nvidia.nix`

### Laptop (Prime hybrid)
- **Check which GPU is active**: `glxinfo | grep "OpenGL renderer"`
- **Force NVIDIA for an app**: `nvidia-offload <app>`
- **GPU monitoring**: `nvtop` or `intel_gpu_top`
- **Finegrained power issues**: Disable `powerManagement.finegrained` in `hosts/laptop/nvidia-prime.nix`

## Custom Scripts

Scripts defined via `writeShellScriptBin` in `modules/system/packages.nix`:

| Script | Purpose |
|--------|---------|
| `screenshot` | Region select with save/discard notification |
| `shot` | Terminal command + output rendered to PNG via charm-freeze |
| `notification-sound-daemon` | Plays sound on D-Bus notifications |
| `volume-up/down/mute` | Volume control with sound feedback |
| `system-info` | Beautiful dashboard with system stats |
| `keybinds` | Colorful keybinding reference |
| `gaming-mode-toggle` | Hyprland: disable/enable all effects (`Super+G`); restores **this host's** tuning, not the desktop's |
| `monitor-mirror-toggle` | Toggle mirroring the laptop panel onto a second monitor (`Super+M`); picks the non-primary external when docked, or pass an output name |
| `runelite-mouse4-daemon` | Mouse4 → Enter while RuneLite is focused (evsieve) |
| `outlook` | Open Outlook PWA |
| `boinc-manager` | BOINC Manager wrapper |
| `nixos-rebuild-flake` | The `nrs` command |

## Overlays

Overlays live in `modules/system/nix.nix`; the wrappers in
`modules/system/packages.nix`.

| Package | Where | Fix |
|---------|-------|-----|
| EDMarketConnector | overlay | SQLAlchemy for Pioneer/ExploData/BioScan plugins |
| winbox4 | overlay | Pins the statically-linked Qt6 binary to XWayland (`QT_QPA_PLATFORM=xcb`) |
| mattermost-desktop | overlay | libstdc++ on the loader path for the bundled koffi FFI module |
| teams-for-linux | overlay | Lifts the 800x600 call-popout cap in `app.asar`; relaxes the Electron sandbox for the CI version check only |
| Lutris | wrapper | Prevents glib module conflicts with Proton |
| OrcaSlicer | wrapper | Zink rendering for NVIDIA Wayland |

## Waydroid (Android apps, NVIDIA accelerated)

> **Disabled since 2026-12-05.** `desktop` now runs CachyOS's signed EAC kernel,
> which is built without `CONFIG_ANDROID_BINDER_IPC`, and it cannot be rebuilt
> without losing the signature (see "Fortnite / Easy Anti-Cheat"). The
> `waydroid.nix` import is commented out in `hosts/desktop/default.nix`; the
> module and `pkgs/waydroid-nvidia/` are untouched. Everything below describes
> the stack as it was, and applies again if EAC is ever dropped.

**Desktop only.** The stack requires the Wayland compositor to run on the NVIDIA
GPU, which rules out the hybrid laptop (upstream documents crashes) and the
Intel-only work laptop.

Driver mode is **`nvidia-prolapse`** — the only mode this build packages
(`--mode venus` and `--mode glibc-shim` are rejected with the reason rather than
accepted and left to fail later). Mesa's **NVK** Vulkan driver runs *inside*
Android against the host's `nvidia` kernel module through the bind-mounted
render node, so there is **no host renderer process, no socket relay and no
render-server unit**. ANGLE still translates guest GLES to Vulkan on top of NVK.

Upstream: <https://github.com/Shiro836/waydroid-nvidia> (release `v0.2.0`,
2026-10-28). Still **not the `CinQwQeggs01` fork** (now
`quinovax/waydroid-nvidia`; the old URL redirects) — but the old disqualifier is
spent now that nothing runs a host renderer, so this is simply "upstream is the
maintained one". The history is in the comment at the top of
`pkgs/waydroid-nvidia/default.nix`.

Still **Android 13 / LineageOS 20 only**. Upstream's README lists Android 17 as
planned and skips 16, so BlueStacks-Desktop equivalence stays blocked on the
image, not on the driver stack.

Design: `docs/superpowers/specs/2026-11-02-waydroid-nvidia-0.2.0-prolapse-design.md`.
The 2026-08-05 design doc is superseded for packaging and driver mode; its
binfmt_misc and virgl SIGSEGV root-cause sections stay accurate history.

Config lives in `modules/system/waydroid.nix`; packages in `pkgs/waydroid-nvidia/`.

Every asset is a hash-pinned `fetchurl` of the same upstream release: the
guest-Android payload plus a `guest-prebuilts` tarball (ANGLE, hwcomposer,
surfaceflinger), the CI-built `native` driver bundle plus the source archive its
Python tooling comes from, and the vendor image (202 MB) with its OTA channel
JSON. Nothing is vendored in git and there is no local payload directory.

Neither guest tarball is what runs under prolapse — the vendor image supplies
ANGLE, hwcomposer, surfaceflinger and the in-guest Vulkan driver as vendor
modules. They are still built and their closure checked, so a broken package
fails before the setup stops the container rather than after.

**Uses the `waydroid-nftables` variant even though this config runs an iptables
firewall.** The kernel is built without `CONFIG_NETFILTER_XTABLES_LEGACY`, and
`waydroid-net.sh` prefers `iptables-legacy` whenever it is on `$PATH`, so the
iptables build fails container start with "Table does not exist". Don't "fix"
this back to `pkgs.waydroid`.

### Provisioning

```bash
sudo waydroid-nvidia-setup -s GAPPS     # runs `waydroid init -s GAPPS` itself when Waydroid is not initialized
waydroid session start                  # or launch Waydroid from the app menu
sudo waydroid shell dumpsys SurfaceFlinger | grep GLES   # expect ANGLE, not llvmpipe
```

`waydroid-nvidia-setup` (root, idempotent) writes the mode-derived properties
and `drm_device` into `/var/lib/waydroid/waydroid.cfg` (mutable state,
deliberately not declarative), then installs upstream's Android **vendor image**
as a vendor module beside your official `system.img`, keeping your official
`vendor.img` as the backup. Installation runs a **release gate** on the live GPU
and kernel module — CI-built test programs are exercised and the image is only
activated if they pass, with logs under `/var/lib/waydroid-nvidia/gate-*`. Any
failure puts the previous image and configuration back.

**Rebuilding is not enough.** The live `waydroid.cfg` on this machine carried
Venus-era keys, which `v0.2.0` refuses to load: a retired path key
(`nvidia_venus_socket` and friends) is a hard error, and a shape key with no
`nvidia_driver_mode` beside it is another. So `sudo waydroid-nvidia-setup` has to
run once after the rebuild before Waydroid will start at all — the container
unit's `verify-active` precondition stops it with that reason until the cfg has
been migrated. With no mode named in the cfg, the setup does the migration: it
drops every `nvidia_*` key this build does not use and the mode-derived
`[properties]` the old script wrote, then defaults to `nvidia-prolapse`. It does
**not** convert a cfg that names another mode — `nvidia_driver_mode = venus` is
refused with the remedy printed
(`sudo sed -i '/^nvidia_driver_mode/d' /var/lib/waydroid/waydroid.cfg`, then
re-run), and nothing is written on that path. Quietly changing a mode someone
chose would be worse than stopping.

**Re-run it after every NVIDIA driver update.** The vendor image is gated on the
kernel module it was built against, and the container refuses to start against
another; `verify-active` names that as the reason. This is deliberately manual —
no pacman/alpm hook (which cannot exist on NixOS anyway), no sudoers rule.

The container is managed declaratively:

```bash
systemctl status waydroid-container.service
```

The unit `Wants=`/`After=` `sys-subsystem-waydroid_nvidia-render.device` — the
name a udev rule gives the NVIDIA render node, which this repo declares itself
because upstream ships that rule only for non-NixOS installs. Two `ExecStartPre`
preconditions run: a stale-`drm_device`/render-node check, then
`driver-mode verify-active`. Its `path` carries `e2fsprogs` and
`nvidia-modprobe`, because the preflight shells out to `debugfs` (to read the
vendor image's `/build.prop`) and falls back to `nvidia-modprobe` if a
`/dev/nvidia*` node is missing.

### ANGLE is mandatory, and must be upstream's build

This image's surfaceflinger has **no Vulkan RenderEngine** — it rejects
`debug.renderengine.backend=skiavk*` with "Unrecognized RenderEngineType" and
falls back to SkiaGL. GL is therefore the only compositor path, so ANGLE is what
decides whether compositing reaches the GPU. The setup writes
`debug.renderengine.backend = skiaglthreaded` for exactly that reason. Without
ANGLE, GL resolves to **llvmpipe** — CPU compositing.

The LineageOS `vendor.img` also ships its own ANGLE for both ABIs, and it *looks*
like it works — it loads and reports a correct renderer string. **Don't use it.**
It fails `eglCreateImageKHR` when the composer imports a gralloc buffer and then
null-derefs in `egl::Image::onDestroy`, killing the composer service and
SurfaceFlinger with it ~20-30 s in (window appears, then vanishes).
Under `nvidia-prolapse` this is structural rather than a bind-mount: upstream's
vendor image replaces the official `vendor.img` wholesale and carries upstream's
ANGLE, so there is no image copy left to override. The old guest-layout
bind-mounts went with the previous driver mode — `nvidia_guest_layout` is not
written, and nothing is mounted out of `/var/lib/waydroid/nv/guest`.

### Optional guest tweaks

Ported from the fork's `waydroid-guest-customize.sh` (real upstream doesn't carry
it). Properties go through `waydroid-nvidia-setup`, so they survive
`waydroid upgrade`; guest state goes through `waydroid-nvidia-tweak`, which needs
a running session and drives it via `waydroid shell` (no adb, no open port).

```bash
# properties — re-run setup with the flags you want (omitting one clears it)
sudo waydroid-nvidia-setup --refresh 240 --density 200 --mouse-fix
sudo waydroid-nvidia-setup --refresh 240 --device-spoof     # + SPOOF_* overrides
sudo waydroid-nvidia-setup --refresh 240 --hwui-gl          # fallback, see below

# guest state — needs a running session
sudo waydroid-nvidia-tweak --webview-gl    # WebView off the Vulkan draw functor
sudo waydroid-nvidia-tweak --mouse         # pointer_speed = -4
sudo waydroid-nvidia-tweak --settings      # hide dev settings, allow sideloading
```

| Flag | Effect |
|------|--------|
| `--mouse-fix` | `cursor_on_subsurface=false` + `fake_touch=*` — makes click-and-drag register as touch (scroll/swipe) instead of mouse-drag (text selection, carousels ignoring drag). `fake_touch` is a wildcard-capable package list, not a boolean — `1` (as some scripts use) matches nothing |
| `--device-spoof` | ~47 props presenting a real phone (default HUAWEI P30 Pro) instead of `waydroid`/`unknown`, which apps like AnTuTu treat as an instant emulator tell. Override with `SPOOF_MODEL`/`SPOOF_BRAND`/`SPOOF_DEVICE`/`SPOOF_HARDWARE`/`SPOOF_PLATFORM`/`SPOOF_SOC`/`SPOOF_CHIPNAME`/`SPOOF_BOARD`/`SPOOF_API_LEVEL` — override them *together*, or setup warns that a mixed identity is itself a tell |
| `--hwui-gl` | Moves **all** app rendering from Vulkan (`skiavk`) to GL (`skiagl`). Still GPU-accelerated via ANGLE, but it gives up the direct Vulkan path — try `--webview-gl` first, which fixes WebView alone |
| `--multi-windows` | Android freeform mode. Note this gives windows *inside* the Waydroid surface, not separate host windows |

Magisk/Zygisk/Shamiko is **not** packaged — it needs the third-party
[WaydroidSU](https://github.com/mistrmochov/WaydroidSU) (`wsu`) plus a manually
downloaded Shamiko zip.

### ARM app support (libhoudini)

Not installed by default. Without it only x86/x86_64 apps run, which excludes a
large share of the Play Store. Enable with:

```bash
sudo waydroid-nvidia-setup --refresh 240 --arm-translation
```

That unpacks Intel's libhoudini into `/var/lib/waydroid/overlay/system` (which
the container overlays onto the guest's `/system`) and sets the abilist +
native-bridge properties. Omitting the flag on a later run removes both again.
Verify in the guest — `armeabi-v7a` and `arm64-v8a` should appear:

```bash
sudo waydroid shell getprop ro.product.cpu.abilist
```

Notes:
- **Proprietary Intel code**, hash-pinned `fetchurl`, so no runtime downloader is
  involved. The pin tracks the repo's `hpe-14` branch, and its donor image is
  Android 14 (GooglePlayGames PC `UKW1.*`) — not Android 13, and not the
  `aow*`/`wsa*` branches, which are separate lineages rather than newer ones.
  `default.nix` carries the full note; don't reintroduce the "Android 13 build"
  framing.
- Translated ARM32 apps go through the guest's 32-bit GL payload (32-bit ANGLE),
  so they stay GPU-accelerated. If an ARM app reports `llvmpipe`/`Lavapipe`, the
  32-bit side is what to check.
- Needs `CONFIG_BINFMT_MISC` on the host (present) — houdini registers the four
  ARM ELF handlers via `/proc/sys/fs/binfmt_misc`. These registrations leak
  from the container onto the *host's* binfmt_misc table (LXC/kernel
  namespace-isolation bug, not ours — see
  [waydroid/waydroid#2221](https://github.com/waydroid/waydroid/issues/2221)),
  which used to freeze host-wide `execve()` until cleared. `waydroid-binfmt-guard`
  (`modules/system/waydroid.nix`) now clears leaked entries continuously from
  boot.
  Full root-cause writeup: `docs/superpowers/specs/2026-08-05-waydroid-nvidia-design.md`
  ("ARM translation stability"). As of that fix, `--arm-translation` boots
  clean and `waydroid show-full-ui` works.
- On AMD hosts `libndk_translation` is the equivalent; this is the Intel path.

### Debugging a session

A crash-looping guest saturates the CPU and can make the desktop unresponsive,
so don't debug with a bare `waydroid session start`. Use the bounded probe — it
takes the sudo prompt up front (`waydroid logcat` needs root), hard-stops via a
systemd `RuntimeMaxSec` backstop, and writes logs to `/tmp/waydroid-probe/`:

```bash
waydroid-nvidia-probe --seconds 60
```

`summary.txt` collects the lines that usually explain a failure, including
`sys.boot_completed` (the only reliable "Android finished booting" signal —
`waydroid status` showing RUNNING only means the *container* started).

Known failure signatures:

| Symptom | Cause |
|---|---|
| `verify-active` fails the container unit: the vendor image was gated on NVIDIA kernel module X, the loaded module is Y | An NVIDIA driver update since provisioning. Re-run `sudo waydroid-nvidia-setup` — the image's RM control/class layouts and its codec list are only verified on the gated module, and the same check refuses at container start, so an unprovisioned update blocks every start, not just the first. |
| `verify-active` fails: a retired path key (`nvidia_venus_socket`, `nvidia_native_root`, `nvidia_rust_driver_root`, `nvidia_glibc_shim_root`) is set, or `nvidia_guest_layout` is set with no `nvidia_driver_mode` | A cfg left by the old Venus-era provisioning. Re-run `sudo waydroid-nvidia-setup`, which strips the keys this build does not use. If the cfg also names `nvidia_driver_mode = venus`, delete that key first (`sudo sed -i '/^nvidia_driver_mode/d' /var/lib/waydroid/waydroid.cfg`) — setup refuses another mode rather than converting it. |
| `sys.boot_completed` never appears in `summary.txt` | The guest never finished booting. Check the container unit's precondition first (`systemctl status waydroid-container.service`) — a gate/mode/config failure means Android never started, so no guest-side symptom exists to find. |
| `dumpsys SurfaceFlinger \| grep GLES` names `llvmpipe` | Compositing fell back to CPU — the vendor image is not the one in use, or `debug.renderengine.backend` is wrong. Re-run the setup. |

## Automations

- **Proton-GE auto-update**: Systemd user timer runs `protonup` 5 minutes after login and weekly. Check status with `systemctl --user status protonup.timer`
- **CurseForge auto-update**: The `nrs` script checks AUR for new versions before each rebuild
- **Garbage collection**: `nh clean` runs weekly, keeps 3 generations and last 3 days
- **Low battery notification** (laptop only): Systemd user timer checks every 2 minutes, warns at 20%, critical at 10%

## Binary Caches

Configured in `modules/system/nix.nix` for faster rebuilds:
- `cache.nixos.org` - Official NixOS cache
- `nix-community.cachix.org` - Pre-built home-manager, nixvim, etc.
- `hyprland.cachix.org` - Pre-built Hyprland and dependencies

## Notes

- Hardware configs are in `hosts/<hostname>/hardware-configuration.nix` (tracked in git for flakes)
- Per-host config in `modules/home/_common.nix`: `primaryMonitor` (DP-1/eDP-1), NVIDIA env vars (desktop-only), VRR setting
- Memory management (zram 100%, systemd-oomd, swappiness) is owned by omarchy's tuning module — see `modules/omarchy.nix`
- SSH askpass: Seahorse with `SSH_ASKPASS_REQUIRE=prefer`
- SSH signing: 1Password via `op-ssh-sign`
- Git identity is per remote (`programs.git.includes` in `modules/home/programs.nix`): github.com repos commit as `Wiggen94 <13270464+Wiggen94@users.noreply.github.com>`, everything else as the full name + work email. Never use the full name in anything GitHub-bound. Keep `[user]` out of `~/.gitconfig` — git reads it after the HM config, so it would override the GitHub identity.
- **Keep `~/.gitconfig` out entirely — for credentials too.** Same mechanism, worse failure: a hand-written `~/.gitconfig` carried `[credential] helper = ""` followed by `/usr/bin/git-credential-manager`. An empty helper value **resets the accumulated helper list**, so it wiped the `https://git.gjermund.xyz` helper from the HM config, then added a GCM binary that does not exist here; git fell through to an interactive "Username for https://git.gjermund.xyz:" / "Password:" prompt. Paperclip's agent runs have no TTY, so their pushes hung or failed, and any manual push asked for a password every time (2026-12-06). `init.defaultBranch` and `credential.https://dev.azure.com.useHttpPath` were moved into `programs.git.settings` before deleting the file, so nothing was lost. Diagnose with `GIT_TRACE=1 git credential fill` — it names every helper actually run. `~/.gitconfig` must not exist; the HM file at `~/.config/git/config` is the only one.
- 1Password browser integration requires `/etc/1password/custom_allowed_browsers`
- Home Manager version warning suppressed (expected with unstable + HM master)
- Bluetooth enabled via `hardware.bluetooth.enable` and blueman
- Flake inputs are pinned in `flake.lock` - run `nix flake update` to update dependencies
- nix-ld enabled for unpatched binaries (CUDA support for BOINC)
- Passwordless sudo for: nixos-rebuild
