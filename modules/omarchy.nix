# Omarchy 4 (quattro) shell — all hosts.
#
# Takes over the desktop stack: SDDM (greetd off), zplug zsh (Oh-My-Zsh off),
# quickshell-based shell, and Hyprland config generation. The user's
# keybindings and looknfeel are preserved via omarchy-hm.nix, which takes over
# the hypr/hm.lua layer (loaded last — its binds win) and reuses the shared
# Lua fragments from modules/home/_common.nix.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = [ inputs.omarchy-nix.nixosModules.default ];

  omarchy = {
    username = "gjermund";
    full_name = "Gjermund Wiggen";
    email_address = "gjermund.wiggen@sikt.no";
    theme = "catppuccin";
    scale = 1;
    # Framework keybindings are off anyway (shadow file in omarchy-hm.nix);
    # keep this empty so the generated bindings.lua binds nothing.
    quick_app_bindings = [ ];
    light_theme_detection = {
      enable = false; # no light-theme switching
    };
    # omarchy's docker_protection inserts a DROP-all rule into Docker's
    # DOCKER-USER chain (only intra-docker/host/established allowed), which
    # cuts ALL container internet access — including the trading firm's
    # LLM API calls. Disable it; the firm's containers need egress.
    firewall.docker_protection = false;
    # NOT enabled: omarchy's nvidia.nix sets the removed
    # `hardware.opengl.driSupport` option, which nixpkgs 25.11 asserts
    # against (mkRemovedOptionModule — any definition errors). Everything
    # that module provides is already covered by the per-host GPU modules
    # (hosts/desktop/nvidia.nix, hosts/laptop/nvidia-prime.nix,
    # hosts/sikt/intel-graphics.nix); its only unique adds (nvtop, WLR_*
    # env vars) are already installed / inert on Hyprland.
    nvidia.enable = false;
    # omarchy's browser enum is only "chromium" | "brave", and neither is what
    # we run — it only drives omarchy's own launch/install helpers, and the
    # launcher we actually use (omarchy-launch-webapp) is shadowed to resolve
    # Helium by xdg-settings in omarchy-hm.nix. Leave this at the default
    # "chromium": the overlay below stubs that package away, and Helium is the
    # default browser via BROWSER env + the mimeapps mkForce in omarchy-hm.nix.
    browser = "chromium";
    terminal = "alacritty";
  };

  # Trim omarchy's default app suite: modules/packages.nix installs these
  # unconditionally with no enable switch. Stubbing beats patching the pinned
  # input — the change stays local and survives upstream bumps. The real
  # packages leave the closure entirely (github-desktop takes its ~2 GiB CEF
  # with it); the error message surfaces any omarchy feature that still calls
  # one of them (the framework's own binds are already dropped by the shadow
  # in omarchy-hm.nix, and nothing autostarts these).
  # chromium is special: nixpkgs' electron (VSCode, CurseForge) builds from
  # chromium.override, so the stub forwards override/overrideAttrs to the real
  # derivation — Electron keeps building, the installed browser is the stub.
  nixpkgs.overlays = [
    (final: prev: {
      chromium = (final.writeShellScriptBin "chromium" "echo 'chromium: removed in modules/omarchy.nix' >&2; exit 1") // {
        override = args: prev.chromium.override args;
        overrideAttrs = f: prev.chromium.overrideAttrs f;
      };
      github-desktop = final.writeShellScriptBin "github-desktop" "echo 'github-desktop: removed in modules/omarchy.nix' >&2; exit 1";
      krita = final.writeShellScriptBin "krita" "echo 'krita: removed in modules/omarchy.nix' >&2; exit 1";
      signal-desktop = final.writeShellScriptBin "signal-desktop" "echo 'signal-desktop: removed in modules/omarchy.nix' >&2; exit 1";
      # vlc needs the same treatment as chromium: nixpkgs defines libvlc as
      # `vlc.override { withQt5 = false; ... }`, and anything depending on
      # libvlc (Plasma 6 did, via phonon-vlc, while it was installed) breaks
      # without it. Forward override/overrideAttrs so libvlc still builds
      # from the real derivation; the installed `vlc` is still the stub.
      vlc = (final.writeShellScriptBin "vlc" "echo 'vlc: removed in modules/omarchy.nix' >&2; exit 1") // {
        override = args: prev.vlc.override args;
        overrideAttrs = f: prev.vlc.overrideAttrs f;
      };
      pinta = final.writeShellScriptBin "pinta" "echo 'pinta: removed in modules/omarchy.nix' >&2; exit 1";
      spotify = final.writeShellScriptBin "spotify" "echo 'spotify: removed in modules/omarchy.nix' >&2; exit 1";
      # dropbox's FHS env drags in firefox-bin (~310 MiB) — both leave.
      dropbox = final.writeShellScriptBin "dropbox" "echo 'dropbox: removed in modules/omarchy.nix' >&2; exit 1";
    })
  ];

  # Tier 1: display manager + zsh. The user's choices (greetd, Oh-My-Zsh) are
  # overridden by omarchy's (SDDM, zplug).
  services.greetd.enable = lib.mkForce false;
  programs.zsh.ohMyZsh.enable = lib.mkForce false;
  # These also auto-add their packages/init via programs.zsh (shell.nix) —
  # zplug owns zsh. autosuggestions comes from omarchy's own zsh module;
  # syntax-highlighting is a zplug plugin in omarchy-hm.nix (it must load
  # after zplug, which the /etc/zshrc init can't guarantee).
  programs.zsh.autosuggestions.enable = lib.mkForce false;
  programs.zsh.syntaxHighlighting.enable = lib.mkForce false;

  # Tier 1: SDDM greeter. omarchy-nix sets `theme = "omarchy"` (a NAME) but
  # nixpkgs 25.11 dropped themePackages, and omarchy's extraPackages wiring
  # only puts the theme in sddm's environment — never the themes dir — so the
  # greeter silently fell back to a stock theme. The theme option accepts a
  # full path: point it at a writable copy that follows the active omarchy
  # theme via omarchy-sddm-sync (boot activation + theme-set hook).
  services.displayManager.sddm.theme = lib.mkForce "${config.home-manager.users.gjermund.home.homeDirectory}/.local/share/sddm/themes/omarchy";

  # omarchy's HM modules keep claiming real files the old setup left on disk
  # (user-dirs.dirs, alacritty.toml, gh config.yml, ...). Live tools re-create
  # these at login/runtime, so plain backups became whack-a-mole: the first
  # activation renames the file to <file>.pre-omarchy, the next one FATALs the
  # whole activation with "would be clobbered" because that backup name is
  # occupied again.
  #
  # backupCommand makes this self-healing: with it set, HM's collision check
  # skips real files entirely (check-link-targets.sh only errors when no
  # backup command is configured) and the link engine hands the move to this
  # wrapper, which rotates any occupied <file>.pre-omarchy aside with a
  # timestamp before backing the live file up. Every activation completes
  # whatever the live files look like; nothing is ever lost.
  home-manager.backupFileExtension = "pre-omarchy";
  home-manager.backupCommand = pkgs.writeShellScript "hm-backup-rotate" ''
    target="$1"
    backup="$target.${config.home-manager.backupFileExtension}"
    if [ -e "$backup" ]; then
      i="$(date +%s)"
      while [ -e "$backup.$i" ]; do i="$((i + 1))"; done
      mv "$backup" "$backup.$i"
    fi
    mv "$target" "$backup"

    # Prune, or the rotation grows without bound: .ssh/config had accumulated
    # 65 config.pre-omarchy.<epoch> copies by 2026-12-01. Keep the 3 newest
    # numbered rotations so a bad activation can still be undone; the bare
    # <file>.pre-omarchy is the live backup and is never touched here.
    #
    # Sort on the epoch suffix, not mtime: activations that collide in the same
    # second give identical mtimes, and `ls -t` then tie-breaks arbitrarily —
    # a test fixture kept the three OLDEST in exactly that case. The suffix is
    # a 10-digit epoch, so a plain reverse byte sort orders it correctly.
    ls -1 "$backup".* 2>/dev/null | LC_ALL=C sort -r | tail -n +4 |
      while IFS= read -r old; do
        rm -f -- "$old"
      done
  '';

  # omarchy-nix swaps in its own patched power-profiles-daemon. The renamed
  # pname means cache.nixos.org never has it, so every host and the CI runner
  # build it — including its umockdev/D-Bus integration tests, which are
  # timing-based. On a loaded CI runner (2026-11-25) three timed out
  # ("daemon did not start in 5 seconds"; test_vanishing_hold hung for 1 h),
  # failing the whole desktop toplevel. Stock nixpkgs ran them already; skip.
  services.power-profiles-daemon.package = lib.mkForce (
    (pkgs.callPackage "${inputs.omarchy-nix}/packages/omarchy-power-profiles-daemon.nix" { })
    .overrideAttrs
      (old: {
        doCheck = false;
        # -Dtests=true makes meson require UMockdev, which only arrives via
        # nativeCheckInputs — gone once doCheck is off.
        mesonFlags = map (f: if f == "-Dtests=true" then "-Dtests=false" else f) old.mesonFlags;
      })
  );

  # ─────────────────────────────────────────────────────────────────────────
  # Hyprland package: nixpkgs', NOT omarchy-nix's hyprland-flake build.
  #
  # omarchy-nix wires every Hyprland site to inputs.hyprland.packages.*, and
  # that flake pins its OWN nixpkgs independently of ours. History: at its
  # 2026-07-18 pin (61b7c44c), when nixos-unstable crossed glibc 2.42 -> 2.44, the flake's
  # Hyprland (glibc 2.42) could no longer dlopen the system Mesa (glibc 2.44,
  # via /run/opengl-driver):
  #
  #   MESA-LOADER: failed to open dri: .../glibc-2.42-67/lib/libm.so.6:
  #     version `GLIBC_2.43' not found (required by .../libgallium-26.2.4.so)
  #   terminate called after throwing an instance of 'std::runtime_error'
  #     what():  CBackend::create() failed!
  #
  # That kills the user session AND the SDDM greeter's own minimal compositor,
  # which aborts ~1s in and leaves VT1 blank — no way to log in at all.
  #
  # `inputs.hyprland.inputs.nixpkgs.follows = "nixpkgs"` is the obvious fix and
  # does NOT build: the hypr* flakes pin each other by version, so building
  # them against a newer nixpkgs skews that graph (hyprtoolkit 0.6.0 requires
  # hyprutils >= 0.14.2; the hyprland flake pins 0.14.0 -> configure fails).
  # The current hyprland pin (0bb2eedc, 2026-11-01) is back on glibc 2.44, so
  # the mismatch is gone for now — but it can recur on any glibc bump.
  #
  # So use pkgs.hyprland: built from THIS nixpkgs it always links the same
  # glibc and Mesa as the rest of the system, and it is in cache.nixos.org.
  # omarchy-nix is kept for its modules, not for its compositor build.
  #
  # Three sites hardcode the flake package; all three need forcing. The fourth
  # is the HM one (modules/omarchy-hm.nix).
  # ─────────────────────────────────────────────────────────────────────────
  programs.hyprland.package = lib.mkForce pkgs.hyprland;
  programs.hyprland.portalPackage = lib.mkForce pkgs.xdg-desktop-portal-hyprland;

  # The greeter compositor. omarchy-nix builds this string in a `let` we can't
  # reach, so the config file is reconstructed here (its static base + the xkb
  # block it appends so the greeter doesn't fall back to us/qwerty) — only the
  # Hyprland binary differs.
  #
  # Emitted as Lua, NOT upstream's .conf: Hyprland picks its parser from the
  # config path's extension (config/ConfigManager.cpp), so a .conf makes the
  # greeter print "You are using the .conf config format, support for which
  # will be removed in Hyprland 0.57" on every login — the main session is
  # already on hyprland.lua. Same settings as upstream's
  # default/sddm/hyprland.conf, translated.
  services.displayManager.sddm.settings.Wayland.CompositorCommand =
    let
      xkb = config.services.xserver.xkb;
      sddmHyprlandConf = pkgs.writeText "sddm-hyprland.lua" ''
        hl.config({
          misc = {
            disable_hyprland_logo = true,
            disable_splash_rendering = true,
            background_color = "rgb(000000)",
            force_default_wallpaper = 0,
            -- The greeter runs bare Hyprland (as upstream does), not via
            -- start-hyprland: SDDM already supervises it, so the watchdog
            -- buys nothing. Without this, 0.57 pops "started without
            -- start-hyprland" on every boot (Compositor.cpp, NO_WATCHDOG).
            disable_watchdog_warning = true,
          },
          animations = {
            enabled = false,
          },
          input = {
            kb_layout = ${builtins.toJSON xkb.layout},
            kb_variant = ${builtins.toJSON xkb.variant},
            kb_options = ${builtins.toJSON xkb.options},
          },
        })
      '';
    in
    lib.mkForce "${pkgs.hyprland}/bin/Hyprland --config ${sddmHyprlandConf}";

  # Tier 1: xdg portal. The shared desktop.nix lists the nixpkgs
  # xdg-desktop-portal-hyprland and omarchy's HM module adds its own git build
  # (portalPackage) — both ship the same user unit name, which makes the
  # user-units derivation fail with "File exists". Keep the GTK/KDE portals
  # and exactly one xdph: programs.hyprland.portalPackage, mkForce'd above to
  # nixpkgs' pkgs.xdg-desktop-portal-hyprland. The GNOME portal
  # is here because omarchy-nix (c5fb576) routes FileChooser to "gnome" (the
  # GTK4/Nautilus picker, which has Network/Connect to Server); without it
  # in this mkForce'd list, open/save dialogs have no backend.
  xdg.portal.extraPortals = lib.mkForce [
    pkgs.xdg-desktop-portal-gtk
    pkgs.xdg-desktop-portal-gnome
    pkgs.kdePackages.xdg-desktop-portal-kde
    config.programs.hyprland.portalPackage
  ];

  # Icons follow the theme: omarchy themes ship an icons.theme naming a Yaru
  # accent variant (Yaru-blue, Yaru-purple, ...) which a theme-set hook
  # applies via dconf (the gsettings path is dead on NixOS — no
  # gsettings-desktop-schemas; see omarchy-hm.nix). Install the Yaru icon
  # set so those names resolve. ark stays because the user's mimeapps
  # reference org.kde.ark.desktop for archives.
  #
  # hiPrio beats omarchy-nix's vendored hyprland-preview-share-picker 0.2.1.
  # 0.2.1 parses monitors via the `hyprland` Rust crate (0.4.0-beta.2), whose
  # WorkspaceBasic requires an `id` that Hyprland 0.57 stopped emitting for an
  # empty specialWorkspace. Monitors::get() and Clients::get() then both fail,
  # and a view is only added to the picker's notebook on Ok — so the windows
  # and outputs pages vanish silently and region is the only tab left. 0.3.1
  # (nixpkgs') drops the crate and reads outputs over Wayland. Same hiPrio
  # collision tactic the omasnap override used before it was withdrawn.
  environment.systemPackages = [
    (lib.hiPrio pkgs.hyprland-preview-share-picker)
    pkgs.yaru-theme
    pkgs.kdePackages.ark
  ];

  # The user's home-manager config stays the base; omarchy's HM modules and
  # the conflict-resolution port (mkForces, hm.lua, shadow, monitors seed)
  # are added on top.
  home-manager.users.gjermund.imports = [
    inputs.omarchy-nix.homeManagerModules.default
    ./omarchy-hm.nix
  ];
}
