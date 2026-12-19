# Opensky — open-source Skydive-style desktop assistant (voice/text, sees the
# screen, clicks/types, draws a click-through overlay). Electron, MIT.
# https://github.com/saadkamal/opensky
#
# Backend: 9Router via Settings → Your AI → "Connect your own server"
# (http://192.168.0.182:20128/v1 + the 9router_api_key). Nothing about the
# connection is in this file — Opensky stores it in its own config dir and
# the key in Secret Service (gnome-keyring).
#
# Launch flags, baked into the `opensky` wrapper so the keybind, desktop
# entry and `opensky --stop` all get them:
#   --no-sandbox          upstream's own .desktop flag; the setuid
#                         chrome-sandbox can't work from an AppImage.
#   --ozone-platform=x11  Opensky wants XWayland on Hyprland and switches to
#                         it from main.js, but that's after Electron has
#                         already picked a backend, and this session exports
#                         ELECTRON_OZONE_PLATFORM_HINT=wayland. The result
#                         was a Wayland main process with an X11 GPU process:
#                         no window ever mapped, and the GPU process
#                         segfaulted three times per launch (2026-12-20).
#
# Hyprland control needs grim (capture), wtype (keys) and wlrctl
# (pointer/scroll), so they ride along in the FHS env. Its in-app self-update
# can't write to the store; bump here instead.
#
# To bump: change version, then
#   nix store prefetch-file https://github.com/saadkamal/opensky/releases/download/v<ver>/Opensky-<ver>-linux-x64.AppImage
# and check the sha256 against the release's SHA256SUMS before pasting the hash.
{
  lib,
  appimageTools,
  fetchurl,
  symlinkJoin,
  makeWrapper,
}:
let
  pname = "opensky";
  version = "0.9.4";

  src = fetchurl {
    url = "https://github.com/saadkamal/opensky/releases/download/v${version}/Opensky-${version}-linux-x64.AppImage";
    # sha256 cb88de8d…f355a0e2, matches the release's SHA256SUMS
    hash = "sha256-y4jejQHDzpYAjU+To19o9Zybt7wCaBM6lfJt2PNVoOI=";
  };

  extracted = appimageTools.extract { inherit pname version src; };

  unwrapped = appimageTools.wrapType2 {
    inherit pname version src;

    extraPkgs =
      pkgs: with pkgs; [
        grim
        wtype
        wlrctl
        libsecret
      ];

    extraInstallCommands = ''
      install -Dm644 ${extracted}/opensky.desktop $out/share/applications/opensky.desktop
      substituteInPlace $out/share/applications/opensky.desktop \
        --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=${pname} %U'
      install -Dm644 ${extracted}/opensky.png $out/share/icons/hicolor/1024x1024/apps/opensky.png
    '';

    meta = {
      description = "Open-source Skydive-style desktop assistant (voice/text, screen overlay)";
      homepage = "https://github.com/saadkamal/opensky";
      license = lib.licenses.mit;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  };
in
symlinkJoin {
  name = "${pname}-${version}";
  inherit (unwrapped) meta;
  paths = [ unwrapped ];
  nativeBuildInputs = [ makeWrapper ];
  postBuild = ''
    wrapProgram $out/bin/${pname} --add-flags "--no-sandbox --ozone-platform=x11"
  '';
}
