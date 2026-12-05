# Fortnite (Easy Anti-Cheat Linux v2) on desktop: the whole system runs
# CachyOS's prebuilt, CachyOS-signed EAC kernel, booted by CachyOS's signed
# systemd-boot, with CachyOS's signed nvidia-open module. Upstream:
# github:xddxdd/nix-cachyos-kernel (docs/eac.md). Experimental, set up
# 2026-12-05.
#
# What this costs on desktop:
#   - kernel pinned to whatever CachyOS signed (7.3.5-2 at setup), not latest
#   - NVIDIA pinned to the signed module's version (620.73.04 at setup;
#     nvidia.nix's `.latest` resolves to it through the EAC package set)
#   - lockdown=integrity + module.sig_enforce=1: no unsigned modules, no
#     hibernation, no kexec
#   - no Waydroid (no binder in this kernel, see default.nix)
#   - iommu.passthrough=0 overrides vm-passthrough.nix's iommu=pt
#   - switch-to-configuration refuses live switches across kernels
#     (system.switch.inhibitors): use `nrs --boot` + reboot for those
#
# Firmware side (NOT in Nix, done once by hand): the CachyOS EAC CA must be in
# the Secure Boot db, and the MSI image execution policy must actually
# enforce. Until then this boots exactly like before (unsigned images run).
#
# To undo: drop this file from flake.nix and re-import waydroid.nix in
# default.nix.
{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.cachyos-kernel.nixosModules.cachyos-eac
    inputs.cachyos-kernel.nixosModules.epic-eac
  ];

  # overlays.default (not .pinned): builds against our nixpkgs, so the NVIDIA
  # userspace comes from our pin and matches what the rest of the system uses.
  nixpkgs.overlays = [ inputs.cachyos-kernel.overlays.default ];

  cachyos-eac.enable = true;
  services.epic-eac.enable = true;

  # Epic's official Linux launcher (Fortnite installs and runs from it).
  environment.systemPackages = [ (pkgs.callPackage ../../pkgs/epic-games-launcher { }) ];

  # The EAC kernel is a prebuilt binary package with no source tree, so
  # kernel-tree userspace tools can't build from it (cpupower — needed by
  # powerManagement.cpuFreqGovernor in default.nix — dies in unpackPhase).
  # Take cpupower from the normal kernel set; it's plain userspace. `extend`
  # keeps the kernel and the signed NVIDIA module identical, which is what the
  # cachyos-eac module asserts.
  boot.kernelPackages = lib.mkForce (
    pkgs.cachyosKernels.linuxPackages-cachyos-eac.extend (
      _: _: { inherit (pkgs.linuxPackages_latest) cpupower; }
    )
  );
}
