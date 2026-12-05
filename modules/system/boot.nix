# Boot loader, kernel, plymouth, desktop zram/swap overrides, tmpfs, sysctl
{
  config,
  pkgs,
  lib,
  inputs,
  hostName,
  ...
}:
{

  # Boot loader
  boot.loader.systemd-boot.enable = true;

  # Use latest stable kernel. mkDefault: desktop replaces it with CachyOS's
  # signed EAC kernel (hosts/desktop/eac.nix).
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;
  boot.kernelModules = [ "ntsync" ];

  # Plymouth boot splash (Catppuccin theme)
  boot.plymouth = {
    enable = true;
    theme = "catppuccin-mocha";
    themePackages = [
      (pkgs.catppuccin-plymouth.override { variant = "mocha"; })
    ];
  };
  # systemd initrd (needed for smooth plymouth) is the only initrd now: nixpkgs
  # removed the scripted one (2026-10), and setting the option is an error.

  # Memory management (zram, OOM, swappiness) is owned by omarchy's tuning.nix
  # — see modules/omarchy.nix. Two deliberate overrides, desktop only.
  #
  # `desktop` is the only host with no disk swap: laptop and sikt each declare a
  # swap partition in their hardware-configuration.nix, desktop declares
  # `swapDevices = [ ]`. So omarchy's zram at 100% of RAM was the *entire* swap
  # tier, which bites in two ways — both measured 2026-09-16 while gaming:
  #
  #   1. zram holds its pages in RAM. At the observed 2.47x zstd ratio, evicting
  #      10 GB returns only ~6 GB and keeps ~4 GB, so under real pressure reclaim
  #      can thrash without ever recovering RAM. Diablo IV ended up with 4 GB of
  #      its working set in zram, faulting it back at ~150/s while the kernel
  #      kept pushing more out — continuous micro-stutter.
  #   2. Nothing sits below zram, so the step after "zram-backed RAM exhausted"
  #      is systemd-oomd killing a process (tuning.nix arms it on app.slice with
  #      ManagedOOMSwap = kill), not spilling to disk.
  #
  # Halving zram caps how much RAM it can hold hostage; the swapfile gives
  # genuinely cold pages somewhere to go that is not RAM, and is the OOM
  # backstop. Priority 10 keeps it strictly below zram's 100, so it is overflow
  # only — hot anon pages still land in zram (~10us/fault) and reach the NVMe
  # (~100us/fault) only once zram is full.
  #
  #
  # swappiness is now overridden below (desktop only). Omarchy sets 150 — above
  # 100, which means "refuse to reclaim file pages, evict anon instead".
  # Measured 2026-11-22 with WoW: Forever running: kswapd was continuously
  # active (pgsteal_kswapd 296M vs 1.17M direct — pressure comes from the zone
  # watermark, not from a shortage), MemFree sat at 675 MB against a `high`
  # watermark of 815 MB, and WoW's working set was 2.5 GB resident plus 2.5 GB
  # in zram, refaulting at ~142 major faults/s on its main thread. Meanwhile
  # ~14.6 GB of droppable page cache was available. With swappiness 150 kswapd
  # splits anon:file eviction 60:40, so it took the game's working set while
  # leaving the cache alone. At 60 (upstream default) the same pressure splits
  # ~10:90 and the cache absorbs it. Note swappiness only weights a reclaim
  # something else must trigger; with WoW closed there was no eviction at all.
  zramSwap.memoryPercent = lib.mkIf (hostName == "desktop") 50;

  # zram disabled on desktop (2026-12-01, by request): a 32 GiB swapfile is the
  # whole swap tier instead. This ALSO fixes a switch failure: zram0 was already
  # configured by an earlier generation, so zram-generator --setup-device cannot
  # write comp_algorithm into /sys/block/zram0/comp_algorithm and exits 1 with
  # EBUSY, failing systemd-zram-setup@zram0.service and aborting
  # switch-to-configuration with status 4. With zram off, zram-generator writes
  # no unit and nothing is left to fail.
  #
  # mkForce, not mkDefault: omarchy's tuning.nix sets zramSwap.enable = true
  # with lib.mkDefault, which a plain `false` would still beat — but other
  # modules could set it too, and this must lose to nothing.
  #
  # Laptop and sikt keep zram: they still have disk swap partitions, and
  # nothing there has failed.
  zramSwap.enable = lib.mkIf (hostName == "desktop") (lib.mkForce false);

  boot.kernel.sysctl."vm.swappiness" = lib.mkIf (hostName == "desktop") 60;

  # The swapfile is the ONLY swap tier right now: zram is disabled above
  # (see the zramSwap block), so this 32 GiB file is what the system actually
  # swaps to. Keep its size an exact multiple of MiB — mkswap-swapfile.service
  # compares `stat -c %s` / 1024 / 1024 against the configured size and, on a
  # mismatch, does `rm -f` + `btrfs filesystem mkswapfile`, i.e. it would
  # recreate the file and throw away whatever swap data was in it. Setting the
  # value to a size the file already has is a no-op. Current file is exactly
  # 34359738368 B = 32768 MiB, which matches 32 * 1024.
  swapDevices = lib.optionals (hostName == "desktop") [
    {
      device = "/swapfile";
      size = 32 * 1024; # MiB
      priority = 10; # below zram's 100; irrelevant while zram is off
    }
  ];

  # Use tmpfs for /tmp (faster, auto-clears on reboot)
  boot.tmp.useTmpfs = true;
  boot.tmp.tmpfsSize = "50%"; # Up to 50% of RAM

  # quiet and splash for clean Plymouth boot; nosgx silences the SGX-disabled boot message
  boot.kernelParams = [
    "quiet"
    "splash"
    "nosgx"
  ];

  # Kernel tuning for performance
  boot.kernel.sysctl = {
    # Network performance - BBR congestion control + TCP fastopen
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.ipv4.tcp_fastopen" = 3; # Enable for both client and server

    # Increase inotify limits (for IDEs, file watchers)
    "fs.inotify.max_user_watches" = 524288;
    "fs.inotify.max_user_instances" = 1024;
  };
}
