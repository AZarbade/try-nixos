{ config, lib, pkgs, ... }:

let
  hyprlandConfig = pkgs.writeText "hyprland.lua" (
    lib.replaceStrings
      [ "@foot@" "@quickshell@" ]
      [ "${pkgs.foot}/bin/foot" "${pkgs.quickshell}/bin/quickshell" ]
      (builtins.readFile ./desktop/hyprland/hyprland.lua)
  );
  sessionCommand = "${lib.getExe pkgs.uwsm} start -e -D Hyprland -F -- /run/current-system/sw/bin/Hyprland -c ${hyprlandConfig}";
  greeterCommand = lib.escapeShellArgs [
    (lib.getExe pkgs.tuigreet)
    "--time"
    "--greeting"
    "Try NixOS"
    "--cmd"
    sessionCommand
  ];
in
{
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  hardware.graphics.enable = true;

  networking.networkmanager.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  services.upower.enable = true;
  security.polkit.enable = true;

  fonts.packages = with pkgs; [
    dejavu_fonts
  ];

  environment.systemPackages = with pkgs; [
    adwaita-icon-theme
    foot
    networkmanager
    quickshell
    wireplumber
  ];

  environment.etc."xdg/quickshell/try-nixos".source = ./desktop/quickshell;

  services.greetd = {
    enable = true;
    useTextGreeter = true;
    settings = {
      terminal.vt = 1;
      initial_session = {
        command = sessionCommand;
        user = "nixos";
      };
      default_session = {
        command = greeterCommand;
        user = "greeter";
      };
    };
  };
}
