# Helium wrapper that makes hardware WebGPU work on NVIDIA + NixOS.
#
# Helium ships its own Vulkan loader and SwiftShader ICD, but two things are
# missing from its closure that stock nixpkgs Chromium has, and without them
# Dawn can only ever return SwiftShader ("No available adapters"):
#
#   1. libpci (pciutils). ANGLE's gpu_info_util/SystemInfo_libpci.cpp dlopens
#      libpci to read real PCI IDs. Without it the GPU is reported as
#      0x0000/0x0000, which makes Chromium set hardwareSupportsVulkan=false and
#      force-disable the webgpu_on_vk_via_gl_interop feature. nixpkgs puts
#      pciutils/lib on Chromium's RUNPATH for exactly this reason; Helium's
#      RUNPATH has no pciutils at all.
#   2. An ICD list that excludes Helium's bundled SwiftShader. Its
#      vk_swiftshader_icd.json advertises api_version 1.0.5, which is below what
#      Dawn/ANGLE request, so instance creation fails with
#      VK_ERROR_INCOMPATIBLE_DRIVER (-9).
#
# Verified on desktop (RTX 5070 Ti, 615.78.08): requestAdapter() returns
# nvidia/blackwell 5/5 runs with this wrapper, and SwiftShader-or-NULL without.
# /run/opengl-driver is the NixOS path to the enabled Vulkan ICD set (Mesa +
# NVIDIA), so this stays correct per host.
#
# --disable-gpu-sandbox used to be part of the fix, not an extra: with the
# default GPU sandbox the adapter was NULL even with the variables above (and
# stock nixpkgs Chromium failed the same way, so it was not Helium-specific —
# the sandboxed GPU process could not bring up the NVIDIA Vulkan device).
# Dropped 2026-12-15: the current Helium/NVIDIA pairing no longer needs it.
# Re-add it, and re-run the requestAdapter() check above, if WebGPU starts
# returning SwiftShader or NULL again.
#
# share/ (helium.desktop + icons) is carried over with Exec= pointed at this
# wrapper. Without it helium.desktop doesn't exist, so the mimeapps defaults
# naming it resolve to nothing and links fall through to Zen.
#
# ## The ozone flag is NOT passed through to upstream's launcher
#
# helium.nix (upstream flake) bakes this into the *makeWrapper* argv:
#
#   --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto}}"
#
# In a makeWrapper argument that is an unexpanded literal: no shell ever runs
# it, so the flag handed to helium is the whole `${NIXOS_OZONE_WL:+...}` text
# rather than a flag or nothing. With NIXOS_OZONE_WL set (this config sets it)
# helium receives that string as a *second target*, and Chromium's headless
# mode rejects any extra positional:
#
#   ERROR:chrome/app/chrome_main.cc:204] Multiple targets are not supported in headless mode.
#
# It exits before opening the DevTools port. Anything that drives Helium as a
# headless CDP browser then fails — Rusty Teams signs in exactly that way and
# reports "chrome did not open debugging port 9222 within 20s".
#
# Fix here rather than upstream: call the un-wrapped upstream launcher
# (opt/helium/helium-wrapper), which sets its own LD_LIBRARY_PATH but adds no
# flags. It is the script that upstream's `bin/helium` wrapper ends up
# exec'ing anyway, so nothing else about the launch changes.
{ lib, writeShellScript, runCommand, heliumBrowser, pciutils }:

let
  # Upstream's stock launcher: environment only, `exec .../helium "$@"`.
  upstreamLauncher = "${heliumBrowser}/opt/helium/helium-wrapper";
  # The flake's own wrapper, kept only when the layout above ever moves.
  launcher =
    if builtins.pathExists upstreamLauncher then
      upstreamLauncher
    else
      "${heliumBrowser}/bin/helium";

  wrapper = writeShellScript "helium" ''
    export LD_LIBRARY_PATH="/run/opengl-driver/lib:${lib.getLib pciutils}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export VK_ICD_FILENAMES="/run/opengl-driver/share/vulkan/icd.d"
    exec ${launcher} "$@"
  '';
in
runCommand "helium" { } ''
  install -Dm755 ${wrapper} $out/bin/helium
  cp -r --no-preserve=mode ${heliumBrowser}/share $out/share
  substituteInPlace $out/share/applications/helium.desktop \
    --replace-fail ${heliumBrowser}/bin/helium $out/bin/helium
''
