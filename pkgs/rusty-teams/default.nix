# Rusty Teams — unofficial native Microsoft Teams client in Rust/GPUI
# (https://github.com/danieldaeschle/rusty-teams). Not in nixpkgs.
#
# Prebuilt, not built from source. Upstream DOES ship a flake.nix, but its CI
# pushes nothing to any binary cache (only a nightly `nix build` on GitHub
# runners), so building here means a full Rust + libwebrtc compile on every
# nixpkgs bump — tens of minutes, no reuse. The release artifact is a single
# 207 MB stripped ELF, so there is no vendored-source story to preserve
# either. Same shape as pkgs/prospect-mail: hash-pinned fetchurl.
#
# Packaged from the .deb rather than the .tar.gz: the tarball is the bare
# binary, the .deb also carries the desktop entry, the hicolor icon set and
# the metainfo XML, which is what the Nix output needs anyway.
#
# ## Why a wrapper and not autoPatchelf
#
# `patchelf --set-rpath` CORRUPTS this binary (patchelf 0.15.2, nixpkgs
# 2026-12-15). It rewrites the 333 794-entry RELA table and the result dies
# before `main` with:
#
#   Inconsistency detected by ld.so: elf_machine_rela_relative:
#   Assertion `ELFW(R_TYPE) (reloc->r_info) == R_X86_64_RELATIVE' failed!
#
# Reproduced in isolation against the unpatched .deb binary, so it is patchelf
# on this ELF, not the derivation. (0.15.2 is what nixpkgs ships; there is no
# newer attribute to bump to.) The wrapper below is the pkgs/helium-webgpu
# pattern instead: leave the binary untouched and put every library on
# LD_LIBRARY_PATH, which is also the only mechanism that works for the
# dlopen'ed half of the set (see below).
#
# The binary's interpreter stays the system `/lib64/ld-linux-x86-64.so.2`,
# which NixOS provides; the unpatched binary was verified against it.
#
# ## Two halves to the library set
#
#   - Linked directly (ELF NEEDED): glib/gio/gobject, ALSA, Pulse, fontconfig,
#     freetype, libxcb, libxkbcommon, libxkbcommon-x11, libstdc++.
#   - dlopen'ed at runtime, so no linker ever recorded them: the window
#     (Wayland/X11), the GPU (Vulkan/EGL/GBM/DRM), call audio and screen
#     sharing (PipeWire, VA-API), and libmpv for in-app chat video. Same set
#     as upstream's flake.nix `runtimeLibraries`.
# #
# ## What this package does NOT provide, and needs from the host
#
#   - Vulkan drivers. `VK_ICD_FILENAMES` is left unset on purpose: NixOS sets
#     it via /run/opengl-driver, and the vendor ICDs (NVIDIA here) only exist
#     there. The system driver libs are on LD_LIBRARY_PATH, though, because
#     the GPU process dlopens libEGL/libGL from that path.
#   - A browser to drive. Sign-in runs a Chromium/Firefox headless with its own
#     profile against teams.cloud.microsoft and borrows the page's MSAL
#     tokens. Automatic = the xdg default browser (Helium here), else the
#     first Chromium-family browser on PATH. The inherited LD_LIBRARY_PATH is
#     harmless there: each browser's own wrapper prepends its own paths, so
#     its libs still win.
#   - The keyring, for Google Calendar refresh tokens (gnome-keyring here).
#
# `is_packaged()` in crates/app-base/src/linux_desktop.rs returns true for any
# executable under /nix/store, so the app does not offer to install itself to
# ~/.local/share and does not self-update. Both correct for Nix.
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  makeWrapper,
  # Linked directly (ELF NEEDED) — the binary will not start without these.
  alsa-lib,
  fontconfig,
  freetype,
  glib,
  libpulseaudio,
  libxcb,
  libxkbcommon,
  # dlopen'ed, so the linker never recorded them.
  libGL,
  libdrm,
  libgbm,
  libva,
  libx11,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  mesa,
  mpv-unwrapped,
  pipewire,
  vulkan-loader,
  wayland,
}:

let
  runtimeLibraries = [
    alsa-lib
    fontconfig
    freetype
    glib
    libGL
    libdrm
    libgbm
    libpulseaudio
    libva
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    mesa
    mpv-unwrapped
    pipewire
    vulkan-loader
    wayland
  ];
in
stdenv.mkDerivation rec {
  pname = "rusty-teams";
  version = "0.12.0";

  src = fetchurl {
    url = "https://github.com/danieldaeschle/rusty-teams/releases/download/v${version}/rusty-teams-${version}-linux-x86_64.deb";
    hash = "sha256-/1Dejlxg5od3K+eoKGx9oeWundCEPyG9/IIbrrb4LJY=";
  };

  nativeBuildInputs = [ dpkg makeWrapper ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile $src | tar -x --no-same-owner
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    # The real binary, not `bin/teams` — the wrapper takes that name.
    install -Dm755 usr/bin/teams $out/libexec/rusty-teams/teams

    cp -r usr/share $out/share
    # Docs (LICENSE, README) are not needed at runtime.
    rm -rf $out/share/doc

    runHook postInstall
  '';

  postFixup = ''
    # /run/opengl-driver/lib carries the host's driver userland (libEGL,
    # libGLX, the NVIDIA libs) that the GPU process dlopens. It is a stable
    # NixOS path, not a build input, hence literal.
    makeWrapper $out/libexec/rusty-teams/teams $out/bin/teams \
      --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${lib.makeLibraryPath runtimeLibraries}"
  '';

  meta = {
    description = "A fast, native Microsoft Teams chat client";
    homepage = "https://github.com/danieldaeschle/rusty-teams";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "teams";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
