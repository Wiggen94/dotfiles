# NixOS Hyprland Configuration

Gjermund's NixOS configuration with Hyprland as the window manager. Supports multiple machines via Nix flakes.

Read the relevant sections of [CLAUDE.md](CLAUDE.md) before changing a subsystem.
It contains the detailed host setup, troubleshooting procedures and project rules.
Use `rg -n '^##' CLAUDE.md` to locate sections. Keep detailed documentation there
so this file stays under the 32,768-byte project instruction budget.

## Project rules

- Prefer Codegraph MCP for code exploration and dependency tracing. Use direct
  reads and text search for exact matches or when the index is incomplete.

- Keep Git identity and credentials in Home Manager (`modules/home/programs.nix`).
  Keep `~/.gitconfig` absent. Never use the full name for GitHub-bound work.
  Use `Wiggen94 <13270464+Wiggen94@users.noreply.github.com>` on GitHub.
- Keep secrets encrypted with sops-nix. See "Secrets (sops-nix)" in CLAUDE.md
  for the separate Home Assistant file and per-host keys.
- Configure Codex MCP in `modules/home/codex-mcp.nix`. Claude Code uses
  `modules/home/claude-mcp.nix`. Keep work traffic isolated from personal 9Router.
- Omarchy owns memory tuning, idle timeouts and monitor hotplug. Read
  "Laptop / Docking Behavior" before changing seeded user files.
- Preserve the signed CachyOS EAC kernel on desktop. Never patch, rebuild or
  re-sign it. See "Fortnite / Easy Anti-Cheat" before changing the boot setup.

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

**Codex never runs `nrs`/`nixos-rebuild` itself.** `nh os switch --ask`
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
