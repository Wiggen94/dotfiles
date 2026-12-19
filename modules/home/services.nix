# protonup auto-update, KDE Connect indicator, nm-applet (sikt), PipeWire idle inhibit, Opensky whisper-server + 9Router adapter
{
  config,
  pkgs,
  lib,
  hostName,
  ...
}:
let
  inherit (import ./_common.nix { inherit lib hostName; }) isWorkHost;
in
{
  # (the user's own quickshell bar unit is gone — omarchy's shell owns the bar)

  # Proton-GE auto-update service (disabled on work hosts)
  systemd.user.services.protonup = lib.mkIf (!isWorkHost) {
    Unit = {
      Description = "Update Proton-GE";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.protonup-ng}/bin/protonup";
      Environment = "PATH=${pkgs.coreutils}/bin";
    };
  };

  # Run on login and weekly (disabled on work hosts)
  systemd.user.timers.protonup = lib.mkIf (!isWorkHost) {
    Unit = {
      Description = "Update Proton-GE weekly and on login";
    };
    Timer = {
      OnBootSec = "5min";
      OnUnitActiveSec = "1week";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  # (tess-miner automine service removed — ~/tess-miner was deleted, so the
  # every-30-min timer only ever failed with 203/EXEC)

  # KDE Connect tray indicator, for the Hyprland session.
  #
  # This used to be a bare `hl.exec_cmd("kdeconnect-indicator")` in the
  # hyprland.start autostart, which didn't stick: the indicator is a
  # StatusNotifierItem client, and at hyprland.start the omarchy shell's tray
  # host doesn't exist yet, so it comes up with nowhere to register and goes
  # away again. There was nothing to bring it back, so the tray icon was
  # simply absent until started by hand.
  #
  # As a unit it gets restarted until it sticks. `Restart = "always"` rather
  # than "on-failure" on purpose: the failure mode above is a *clean* exit,
  # which on-failure would ignore.
  systemd.user.services.kdeconnect-indicator = {
    Unit = {
      Description = "KDE Connect tray indicator";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      # Gate on the compositor rather than the target: uwsm finalizes
      # XDG_CURRENT_DESKTOP into the systemd user environment, and an unmet
      # Condition* marks the unit skipped rather than failed, so any other
      # session leaves it quietly inactive instead of tripping the start limit.
      #
      # ConditionEnvironment rather than an ExecCondition shell test: systemd
      # expands `$VAR` in Exec lines itself before the shell would see it, so
      # the shell form is both redundant and broken when the variable is unset.
      ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
      # Don't hammer it if something is genuinely broken.
      StartLimitIntervalSec = 300;
      StartLimitBurst = 20;
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.kdePackages.kdeconnect-kde}/bin/kdeconnect-indicator";
      Restart = "always";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # NetworkManager tray applet, work laptop only.
  #
  # NetworkManager is already the backend on every host; this only adds its
  # own front end. The omarchy shell's network panel can't drive eduroam:
  # Quickshell.Networking never lists 802.1x networks, so connecting,
  # switching and editing the profile all go wrong there (the
  # gjermund.network clone in omarchy-hm.nix only patches over the display
  # side). nm-applet handles enterprise Wi-Fi natively, acts as the secret
  # agent for the EAP password prompt, and ships nm-connection-editor for
  # the TTLS/PAP + /etc/eduroam-ca.pem settings.
  #
  # Same unit shape as kdeconnect-indicator above, for the same reason: it is
  # a StatusNotifierItem client (`--indicator`) and has to wait for the
  # omarchy shell's tray host to exist.
  home.packages = lib.mkIf isWorkHost [ pkgs.networkmanagerapplet ];

  systemd.user.services.nm-applet = lib.mkIf isWorkHost {
    Unit = {
      Description = "NetworkManager tray applet";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
      StartLimitIntervalSec = 300;
      StartLimitBurst = 20;
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.networkmanagerapplet}/bin/nm-applet --indicator";
      Restart = "always";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Hold a Wayland idle inhibitor whenever anything plays audio through
  # PipeWire. The omarchy-shell idle service locks after 5 minutes and
  # respects idle inhibitors, but Zen only raises one for *fullscreen*
  # video — so windowed YouTube/Twitch/etc. would lock mid-watch. This
  # covers every audio-playing app (browsers, mpv, ...) regardless.
  systemd.user.services.wayland-pipewire-idle-inhibit = {
    Unit = {
      Description = "Inhibit Wayland idle while audio plays via PipeWire";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.wayland-pipewire-idle-inhibit}/bin/wayland-pipewire-idle-inhibit --wayland";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Local speech-to-text for Opensky (pkgs/opensky). Its Linux build ships no
  # Whisper; it expects a stock whisper.cpp `whisper-server` on
  # 127.0.0.1:8178 (/health + /inference), which is what this is — the
  # upstream guide's npm helper just builds the same thing from source.
  # Opensky sends the language with each request, so `-l auto` is only the
  # fallback. CPU build with the multilingual `small` model (488 MB, ~1 GB
  # RAM, no VRAM): upstream's 12-command test had small at 10/12 vs base 8/12.
  # Loopback only; audio never leaves the machine.
  systemd.user.services.opensky-whisper =
    let
      model = pkgs.fetchurl {
        url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin";
        # = the LFS sha256 1be3a9b2…fffea987b Hugging Face publishes
        hash = "sha256-G+OpsgY4Z7k35k4ux0gzZKeZF+FX+pjF2UtcH//qmHs=";
      };
    in
    {
      Unit = {
        Description = "whisper.cpp speech server for Opensky voice";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "simple";
        ExecStart = "${pkgs.whisper-cpp}/bin/whisper-server --host 127.0.0.1 --port 8178 --model ${model} --language auto --threads 8";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };

  # Loopback adapter Opensky connects to (127.0.0.1:20129/v1, key field left
  # empty) instead of 9Router directly: 9Router streams any request that
  # omits "stream", which made Opensky's model test fail for every model.
  # Details in pkgs/opensky/9router-shim.py. Adds the 9Router key from sops
  # per request, so Opensky never stores a copy.
  systemd.user.services.opensky-9router = {
    Unit = {
      Description = "Loopback 9Router adapter for Opensky";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.python3}/bin/python3 -I ${../../pkgs/opensky/9router-shim.py} 20129 http://192.168.0.182:20128 /run/secrets/9router_api_key";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

}
