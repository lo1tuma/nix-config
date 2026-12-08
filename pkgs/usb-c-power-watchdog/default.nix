{ pkgs }:

let
  node = pkgs.nodejs-slim_26;
in
assert pkgs.lib.assertMsg (pkgs.lib.versionAtLeast node.version "26.14")
  "usb-c-power-watchdog needs node:ffi toFunction, which Node ${node.version} lacks";
pkgs.writeShellScriptBin "usb-c-power-watchdog" ''
  exec ${node}/bin/node --disable-warning=ExperimentalWarning ${./watchdog.ts} "$@"
''
