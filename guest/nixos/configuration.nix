{ config, lib, pkgs, ... }:

let
  hostConfig = pkgs.writeScript "try-omarchy-host-config" (builtins.readFile ./host-config);
  guestStatus = pkgs.writeScript "try-omarchy-guest-status" (builtins.readFile ./guest-status);
in
{
  system.stateVersion = "26.11";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;

  boot.growPartition = true;

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
    autoResize = true;
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
    options = [ "umask=0077" ];
  };

  boot.initrd.availableKernelModules = [
    "virtio_net"
    "virtio_pci"
    "virtio_mmio"
    "virtio_blk"
    "virtio_scsi"
    "9p"
    "9pnet_virtio"
    "virtiofs"
    "virtio_input"
  ];

  boot.initrd.kernelModules = [
    "virtio_balloon"
    "virtio_console"
    "virtio_rng"
    "virtio_gpu"
  ];

  boot.kernelParams = [
    "console=hvc0"
    "console=tty0"
    "arm64.nosme"
  ];

  networking.hostName = "try-nixos";
  networking.useDHCP = true;

  users.users.nixos = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
  };

  security.sudo.wheelNeedsPassword = false;
  services.getty.autologinUser = "nixos";

  documentation.enable = false;
  documentation.man.enable = false;

  systemd.services.try-omarchy-host-config = {
    description = "Read the Try Omarchy launcher settings for this boot";
    wantedBy = [ "sysinit.target" ];
    after = [ "local-fs.target" ];
    before = [ "sysinit.target" "shutdown.target" ];
    conflicts = [ "shutdown.target" ];
    unitConfig.DefaultDependencies = false;
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ImportCredential = [ "tryomarchy.host" ];
      ExecStart = "${hostConfig}";
    };
  };

  systemd.services.try-omarchy-guest-status = {
    description = "Report Try Omarchy guest status to the Mac app";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    unitConfig.ConditionPathExists = "/dev/virtio-ports/dev.tryomarchy.guest";
    path = [ pkgs.coreutils pkgs.gnused ];
    serviceConfig = {
      ExecStart = "${guestStatus}";
      Restart = "always";
      RestartSec = 5;
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = "yes";
      PrivateTmp = true;
    };
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="virtio-ports", ATTR{name}=="dev.tryomarchy.guest", TAG+="systemd", ENV{SYSTEMD_WANTS}="try-omarchy-guest-status.service"
  '';
}
