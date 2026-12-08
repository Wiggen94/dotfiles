# Epic Games Launcher — Epic's official Linux build (AppImage, "Launcher
# Preview" beta), hash-pinned and wrapped in an FHS env. Used on desktop for
# Fortnite (EAC Linux v2); see hosts/desktop/eac.nix.
#
# Two NixOS problems are handled here (both found by
# github:Afterlight0338/fortnite-nixos-claudified, 2026-12-03):
#   - missing libraries: the AppImage dies on libgpg-error.so.0 without them
#     (extraPkgs below).
#   - EAC's first-launch installer unpacks itself to /tmp inside the sandbox
#     and runs it via systemd-run OUTSIDE it, so a private /tmp fails with
#     "Easy Anti-Cheat service installation failed with 203". wrapType2's
#     FHS env shares the host /tmp by default (privateTmp = false; only
#     steam-run isolates it) — keep it that way.
#
# To bump: `curl -sIL` the stable URL in the comment below, take the
# versioned Location it redirects to, and refresh version/build/hash.
{
  lib,
  appimageTools,
  fetchurl,
}:
let
  pname = "epic-games-launcher";
  version = "0.131.0";
  build = "g4f9ec1e";

  # Stable entry point (redirects to the newest build):
  # https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncher-x86_64.AppImage
  src = fetchurl {
    url = "https://content-download-egs.distro.on.epicgames.com/Builds/EGLv2/${version}%2B${build}/Linux/EpicGamesLauncher-x86_64.AppImage";
    name = "EpicGamesLauncher-${version}-x86_64.AppImage";
    hash = "sha256-+5pDoUDrcXd1MKoAfrYYCLF8iLGzSFmlhq8L4T80YWY=";
  };

  extracted = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraPkgs =
    pkgs: with pkgs; [
      libgpg-error
      libgcrypt
      e2fsprogs
      gmp
      # The launcher runs GE-Proton directly in this env, not inside Steam's
      # runtime, and GE-Proton doesn't bundle GnuTLS: Wine's secur32/bcrypt
      # dlopen libgnutls.so.30 from the host. Without it every HTTPS
      # handshake from the game fails, and EAC's bootstrapper stops with
      # "Connection to the Content Distribution Network failed! Curl Code: 35".
      gnutls
    ];

  extraInstallCommands = ''
    install -Dm644 ${extracted}/epic-games-launcher.desktop \
      $out/share/applications/epic-games-launcher.desktop
    substituteInPlace $out/share/applications/epic-games-launcher.desktop \
      --replace-fail 'Exec=EpicGamesLauncher' 'Exec=${pname}'
    install -Dm644 ${extracted}/EpicGamesLauncher.png \
      $out/share/icons/hicolor/256x256/apps/EpicGamesLauncher.png
  '';

  meta = {
    description = "Epic Games Launcher (official Linux build)";
    homepage = "https://launcher.epicgames.com";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
