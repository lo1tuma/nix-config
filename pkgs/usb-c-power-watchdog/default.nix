{ pkgs }:

pkgs.stdenv.mkDerivation {
  pname = "usb-c-power-watchdog";
  version = "1.0.0";
  src = ./watchdog.cpp;
  dontUnpack = true;

  buildPhase = ''
    $CXX -std=c++17 -O2 -Wall -Wextra \
      -o usb-c-power-watchdog $src \
      -framework CoreFoundation -framework IOKit
  '';

  installPhase = ''
    install -Dm755 usb-c-power-watchdog $out/bin/usb-c-power-watchdog
  '';

  meta = {
    description = "Hard-resets a USB-C port whose charger is connected without USB Power Delivery";
    platforms = pkgs.lib.platforms.darwin;
    mainProgram = "usb-c-power-watchdog";
  };
}
