{ pkgs, ... }:

let
  watchdog = import ../pkgs/usb-c-power-watchdog { inherit pkgs; };
  logFile = "/var/log/usb-c-power-watchdog.log";
in
{
  environment.systemPackages = [ watchdog ];
  launchd.daemons.usb-c-power-watchdog = {
    command = "${watchdog}/bin/usb-c-power-watchdog";
    serviceConfig = {
      RunAtLoad = true;
      StartInterval = 900;
      ProcessType = "Background";
      StandardOutPath = logFile;
      StandardErrorPath = logFile;
    };
  };
}
