{ pkgs }:

let
  go =
    if pkgs.lib.versionAtLeast pkgs.buildPackages.go.version "1.26.7" then
      pkgs.buildPackages.go
    else
      pkgs.buildPackages.go_1_26.overrideAttrs (_: {
        version = "1.26.10";
        src = pkgs.fetchurl {
          url = "https://go.dev/dl/go1.26.10.src.tar.gz";
          hash = "sha256-/WPog7ovK/ypPBZGsx6+9j4rHk0rMXyXidl2po2B828=";
        };
      });
  buildGoModule = pkgs.buildGoModule.override { inherit go; };
in
buildGoModule rec {
  pname = "tmux-remux";
  version = "0.9.0";

  src = pkgs.fetchFromGitHub {
    owner = "noamsto";
    repo = pname;
    rev = "v${version}";
    hash = "sha256-6jBrtD0xVbRxCMamBdQwO+KKIRGLMmqLAH4Uo/JXfkc=";
  };

  vendorHash = "sha256-NnRWCBGoHxssUogZ+1nazjVysGpqLl2RjN4EKIuifps=";
  patches = [ ./layout-only.patch ];
  subPackages = [ "cmd/tmux-remux" ];
  ldflags = [ "-s" "-w" "-X main.Version=${version}" ];
  nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
  doCheck = true;
  preCheck = ''
    subPackages=""
  '';

  postInstall = ''
    wrapProgram "$out/bin/tmux-remux" \
      --set-default TMUX_TMPDIR ${if pkgs.stdenv.hostPlatform.isDarwin then "/private/tmp" else "/tmp"} \
      --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.tmux ]}
  '';

  meta = {
    description = "Tmux state persistence with layout-only restoration";
    homepage = "https://github.com/noamsto/tmux-remux";
    license = pkgs.lib.licenses.mit;
    mainProgram = "tmux-remux";
  };
}
