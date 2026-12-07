{ pkgs }:

pkgs.writeShellScriptBin "usb-c-power-watchdog" ''
  exec ${pkgs.nodejs-slim_26}/bin/node --disable-warning=ExperimentalWarning ${./watchdog.ts} "$@"
''
