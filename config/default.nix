{ lib, pkgs, ... }:

let
  primaryUser = "mschreck";
  homeDir = "/Users/${primaryUser}";
  configDir = "${homeDir}/.config";
  repoRoot = "${homeDir}/projects/nix-config";
  localSettings = lib.recursiveUpdate (import ./local-settings-default.nix) (
    if builtins.pathExists ./local-settings.nix then import ./local-settings.nix else { }
  );
  systemZsh = "/run/current-system/sw/bin/zsh";
  gitHooksDisabledEverywhere = {
    GIT_CONFIG_COUNT = "1";
    GIT_CONFIG_KEY_0 = "core.hooksPath";
    GIT_CONFIG_VALUE_0 = "/non-existing-path-to-prevent-hooks";
  };
  perUserLinks = {
    ".gitconfig" = "/etc/per-user/.gitconfig";
    ".gitignore" = "/etc/per-user/.gitignore";
    ".npmrc" = "/etc/per-user/.npmrc";
    ".config/alacritty" = "/etc/per-user/alacritty";
  };
  linkCommand = path: target: "ln -sfn ${target} ${homeDir}/${path}";
  activationLinks = lib.mapAttrsToList linkCommand perUserLinks;
  trackpadDefaults = ''
    /usr/bin/defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
    /usr/bin/defaults write com.apple.AppleMultitouchTrackpad TrackpadRightClick -bool true
    /usr/bin/defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -bool false
    /usr/bin/defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerVertSwipeGesture -int 2
    /usr/bin/defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerVertSwipeGesture -int 2
    /usr/bin/defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
    /usr/bin/defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadRightClick -bool true
    /usr/bin/defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -bool false
    /usr/bin/defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerVertSwipeGesture -int 2
    /usr/bin/defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadFourFingerVertSwipeGesture -int 2
    /usr/bin/defaults write NSGlobalDomain com.apple.trackpad.enableSecondaryClick -bool true
    /usr/bin/defaults write NSGlobalDomain com.apple.trackpad.threeFingerDragGesture -bool false
    /usr/bin/defaults write NSGlobalDomain com.apple.trackpad.threeFingerVertSwipeGesture -int 2
    /usr/bin/defaults write NSGlobalDomain com.apple.trackpad.fourFingerVertSwipeGesture -int 2
  '';
  reduceSpotlightIndexing = ''
    /usr/bin/mdutil -i off /nix >/dev/null 2>&1 || true
  '';
  disableBackgroundWake = ''
    /usr/bin/pmset -a powernap 0 tcpkeepalive 0 >/dev/null 2>&1 || true
  '';
  configureFirewallLogging = ''
    /usr/bin/defaults write /Library/Preferences/com.apple.alf loggingenabled -bool true >/dev/null 2>&1 || true
    /usr/bin/defaults write /Library/Preferences/com.apple.alf loggingoption -string brief >/dev/null 2>&1 || true
    launchctl kickstart -k system/com.apple.alf >/dev/null 2>&1 || true
  '';
  disableTtyWake = ''
    /usr/bin/pmset -a ttyskeepawake 0 >/dev/null 2>&1 || true
  '';
  disableProximityWake = ''
    /usr/bin/pmset -a proximitywake 0 >/dev/null 2>&1 || true
  '';
  installNixDeveloperCommands = ''
    /bin/mkdir -p /usr/local/bin
    for command in git python3; do
      target="/run/current-system/sw/bin/$command"
      link="/usr/local/bin/$command"
      if [ -L "$link" ] && [ "$(/usr/bin/readlink "$link")" = "$target" ]; then
        continue
      fi
      if [ -e "$link" ] || [ -L "$link" ]; then
        echo "warning: $link already exists; keeping it" >&2
      else
        /bin/ln -s "$target" "$link"
      fi
    done
  '';
  warnEnforcedUpdate = ''
    latest=$(/usr/bin/log show --last 26h \
      --predicate 'process == "softwareupdated" AND eventMessage CONTAINS "EnforcedInstallDate"' 2>/dev/null \
      | /usr/bin/grep -oE 'EnforcedInstallDate:[0-9-]+T[0-9:]+\|VersionString:[0-9.]+' \
      | /usr/bin/sort -u | /usr/bin/tail -1)
    [ -n "''${latest:-}" ] || exit 0
    enforced=''${latest#EnforcedInstallDate:}
    enforced=''${enforced%%|*}
    target=''${latest##*VersionString:}
    installed=$(/usr/bin/sw_vers -productVersion)
    newest=$(printf '%s\n%s\n' "$target" "$installed" | /usr/bin/sort -V | /usr/bin/tail -1)
    [ "$newest" != "$installed" ] || exit 0
    deadline=$(/bin/date -j -f '%Y-%m-%dT%H:%M:%S' "$enforced" +%s 2>/dev/null) || exit 0
    [ "$deadline" -gt "$(/bin/date +%s)" ] || exit 0
    /usr/bin/osascript -e "display notification \"macOS will force-install ''${target} and RESTART at ''${enforced}. Save your work and install on your own terms first: sudo softwareupdate -ia --restart\" with title \"MDM update deadline approaching\" sound name \"Basso\"" >/dev/null 2>&1 || true
  '';
  resetAlacrittyTccGrantsOnUpgrade = ''
    marker="$HOME/.cache/alacritty-tcc-grants-store-path"
    [ "$(/bin/cat "$marker" 2>/dev/null)" = "${pkgs.alacritty}" ] && exit 0
    /usr/bin/tccutil reset All org.alacritty >/dev/null 2>&1 || true
    /bin/mkdir -p "$(/usr/bin/dirname "$marker")"
    echo "${pkgs.alacritty}" > "$marker"
  '';
  tmuxRemux = import ../pkgs/tmux-remux { inherit pkgs; };
  tmuxRemuxBackground = ">/dev/null 2>/dev/null || true";
  tmuxRemuxConfig = pkgs.runCommand "tmux-remux.conf" { } ''
    ${tmuxRemux}/bin/tmux-remux triggers \
      --tmux-version=${pkgs.tmux.version} \
      --bin=${tmuxRemux}/bin/tmux-remux \
      --auto-restore=off > "$out"
    ${pkgs.gnused}/bin/sed -i '/^set-hook -g -B /d' "$out"
    ${pkgs.gnused}/bin/sed -i '/^set-hook .*run-shell -b /s@"\x27$@ ${tmuxRemuxBackground}"\x27@' "$out"
  '';
  tmuxLauncher = pkgs.writeShellScriptBin "tm" ''
    set -eu

    if ! tmux has-session >/dev/null 2>&1; then
      tmux start-server \; set-option -s exit-empty off
      ${tmuxRemux}/bin/tmux-remux restore --auto
      if ! tmux has-session >/dev/null 2>&1; then
        tmux new-session -d
      fi
      tmux set-option -s exit-empty on
    fi
    exec tmux attach
  '';
  tmuxAttachLatest = pkgs.writeShellScriptBin "tmux-attach-latest" ''
    exec ${tmuxLauncher}/bin/tm "$@"
  '';
  disableAirPlayReceiver = ''
    airplay_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout system/com.apple.AirPlayXPCHelper >/dev/null 2>&1 || true
    launchctl disable system/com.apple.AirPlayXPCHelper >/dev/null 2>&1 || true

    launchctl bootout "$airplay_gui_domain"/com.apple.AirPlayUIAgent >/dev/null 2>&1 || true
    launchctl disable "$airplay_gui_domain"/com.apple.AirPlayUIAgent >/dev/null 2>&1 || true
  '';
  disableAirDrop = ''
    sharing_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout "$sharing_gui_domain"/com.apple.sharingd >/dev/null 2>&1 || true
    launchctl disable "$sharing_gui_domain"/com.apple.sharingd >/dev/null 2>&1 || true
  '';
  disableDictation = ''
    dictation_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout "$dictation_gui_domain"/com.apple.DictationIM >/dev/null 2>&1 || true
    launchctl disable "$dictation_gui_domain"/com.apple.DictationIM >/dev/null 2>&1 || true
  '';
  disableVoiceOver = ''
    voiceover_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout "$voiceover_gui_domain"/com.apple.VoiceOver >/dev/null 2>&1 || true
    launchctl disable "$voiceover_gui_domain"/com.apple.VoiceOver >/dev/null 2>&1 || true
  '';
  disableSwitchControl = ''
    switch_control_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout "$switch_control_gui_domain"/com.apple.AssistiveControl >/dev/null 2>&1 || true
    launchctl disable "$switch_control_gui_domain"/com.apple.AssistiveControl >/dev/null 2>&1 || true
  '';
  disableDwellControl = ''
    dwell_control_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout "$dwell_control_gui_domain"/com.apple.DwellControl >/dev/null 2>&1 || true
    launchctl disable "$dwell_control_gui_domain"/com.apple.DwellControl >/dev/null 2>&1 || true
  '';
  disableRemoteAppleEvents = ''
    if ! remote_apple_events_output=$(/usr/sbin/systemsetup -setremoteappleevents off 2>&1); then
      printf 'warning: could not update the Remote Apple Events setting via systemsetup (%s). Disabling AEServer with launchctl.\n' "$remote_apple_events_output" >&2
    fi
    /bin/launchctl disable system/com.apple.AEServer
    if /bin/launchctl print system/com.apple.AEServer >/dev/null 2>&1; then
      /bin/launchctl bootout system/com.apple.AEServer
    fi
  '';
  disableRemoteManagement = ''
    remote_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout system/com.apple.screensharing >/dev/null 2>&1 || true
    launchctl disable system/com.apple.screensharing >/dev/null 2>&1 || true

    launchctl bootout system/com.apple.RemoteDesktop.PrivilegeProxy >/dev/null 2>&1 || true
    launchctl disable system/com.apple.RemoteDesktop.PrivilegeProxy >/dev/null 2>&1 || true

    launchctl bootout system/com.apple.remotemanagementd >/dev/null 2>&1 || true
    launchctl disable system/com.apple.remotemanagementd >/dev/null 2>&1 || true

    launchctl bootout "$remote_gui_domain"/com.apple.RemoteDesktop.agent >/dev/null 2>&1 || true
    launchctl disable "$remote_gui_domain"/com.apple.RemoteDesktop.agent >/dev/null 2>&1 || true

    launchctl bootout "$remote_gui_domain"/com.apple.RemoteManagementAgent >/dev/null 2>&1 || true
    launchctl disable "$remote_gui_domain"/com.apple.RemoteManagementAgent >/dev/null 2>&1 || true

    launchctl bootout "$remote_gui_domain"/com.apple.screensharing.agent >/dev/null 2>&1 || true
    launchctl disable "$remote_gui_domain"/com.apple.screensharing.agent >/dev/null 2>&1 || true

    launchctl bootout "$remote_gui_domain"/com.apple.screensharing.MessagesAgent >/dev/null 2>&1 || true
    launchctl disable "$remote_gui_domain"/com.apple.screensharing.MessagesAgent >/dev/null 2>&1 || true
  '';
  disableFileSharing = ''
    launchctl bootout system/com.apple.smbd >/dev/null 2>&1 || true
    launchctl disable system/com.apple.smbd >/dev/null 2>&1 || true
  '';
  disableInternetSharing = ''
    launchctl bootout system/com.apple.NetworkSharing >/dev/null 2>&1 || true
    launchctl disable system/com.apple.NetworkSharing >/dev/null 2>&1 || true
  '';
  disableMediaSharing = ''
    media_gui_domain="gui/$(id -u -- ${primaryUser})"
    launchctl bootout "$media_gui_domain"/com.apple.amp.mediasharingd >/dev/null 2>&1 || true
    launchctl disable "$media_gui_domain"/com.apple.amp.mediasharingd >/dev/null 2>&1 || true
  '';
  disableContentCaching = ''
    cache_gui_domain="gui/$(id -u -- ${primaryUser})"

    launchctl bootout system/com.apple.AssetCache.builtin >/dev/null 2>&1 || true
    launchctl disable system/com.apple.AssetCache.builtin >/dev/null 2>&1 || true

    launchctl bootout system/com.apple.AssetCacheManagerService >/dev/null 2>&1 || true
    launchctl disable system/com.apple.AssetCacheManagerService >/dev/null 2>&1 || true

    launchctl bootout system/com.apple.AssetCacheTetheratorService >/dev/null 2>&1 || true
    launchctl disable system/com.apple.AssetCacheTetheratorService >/dev/null 2>&1 || true

    launchctl bootout system/com.apple.AssetCacheLocatorService >/dev/null 2>&1 || true
    launchctl disable system/com.apple.AssetCacheLocatorService >/dev/null 2>&1 || true

    launchctl bootout "$cache_gui_domain"/com.apple.AssetCache.agent >/dev/null 2>&1 || true
    launchctl disable "$cache_gui_domain"/com.apple.AssetCache.agent >/dev/null 2>&1 || true
  '';
  disableLocationServices = ''
    location_gui_domain="gui/$(id -u -- ${primaryUser})"

    /usr/bin/defaults write /private/var/db/locationd/Library/Preferences/ByHost/com.apple.locationd LocationServicesEnabled -int 0 >/dev/null 2>&1 || true
    find /private/var/db/locationd/Library/Preferences/ByHost -maxdepth 1 -name 'com.apple.locationd*.plist' -exec /usr/sbin/chown _locationd:_locationd {} + >/dev/null 2>&1 || true

    launchctl bootout system/com.apple.locationd >/dev/null 2>&1 || true
    launchctl disable system/com.apple.locationd >/dev/null 2>&1 || true

    launchctl bootout "$location_gui_domain"/com.apple.CoreLocationAgent >/dev/null 2>&1 || true
    launchctl disable "$location_gui_domain"/com.apple.CoreLocationAgent >/dev/null 2>&1 || true
  '';
  catppuccinTmux = pkgs.tmuxPlugins.mkTmuxPlugin {
    pluginName = "catppuccin";
    version = "2.3.0";
    src = pkgs.fetchFromGitHub {
      owner = "catppuccin";
      repo = "tmux";
      rev = "v2.3.0";
      sha256 = "sha256-3CJRQCgS8NAN7vOLBjNGiHbGXTIrIyY/FLmfZrXcEYc=";
    };
  };
in
{
  imports = [
    ./agent-dotfiles.nix
    ./defaults-activation.nix
    ./usb-c-power-watchdog.nix
    ./worktree-cleanup.nix
    (builtins.fetchurl {
      name = "tcc-stable.nix";
      url = "https://git.rschanz.org/nix-files/raw/f5992e289a898997de6b16e01acc53cabeb090b2/modules/darwin/tcc-stable/default.nix";
      sha256 = "sha256-MNEa+6AhK9InyJHGMfbDwm1Gu2KT0GsNfP3/qK/8e9M=";
    })
  ];

  system.primaryUser = primaryUser;
  local.tccStable = {
    enable = true;
    identity = "Nix Local Code Signing";
    packages.tmux.binaries = [ "tmux" ];
  };
  environment.etc = {
    "per-user/alacritty/alacritty.toml".text = import ../dotfiles/alacritty.nix {
      shellProgram = systemZsh;
    };
    "per-user/.gitconfig".text = import ../dotfiles/gitconfig.nix {
      git = localSettings.git;
    };
    "per-user/.gitignore".text = import ../dotfiles/gitignore.nix { };
    "per-user/.npmrc".text = import ../dotfiles/npmrc.nix { };
    "nix/nix.custom.conf".text = ''
      max-jobs = 32
      cores = 8
      nix-path = nixpkgs=${localSettings.nix.nixpkgsSource}
      auto-optimise-store = ${lib.boolToString localSettings.nix.autoOptimiseStore}
    '';
  };
  system.activationScripts.postActivation.text = lib.concatStringsSep "\n" (
    [
      "mkdir -p ${configDir}"
      disableBackgroundWake
      configureFirewallLogging
      disableTtyWake
      disableProximityWake
      installNixDeveloperCommands
      disableAirPlayReceiver
      disableAirDrop
      disableDictation
      disableVoiceOver
      disableSwitchControl
      disableDwellControl
      reduceSpotlightIndexing
      disableRemoteAppleEvents
      disableRemoteManagement
      disableFileSharing
      disableInternetSharing
      disableMediaSharing
      disableContentCaching
      disableLocationServices
      trackpadDefaults
    ]
    ++ activationLinks
  );
  environment.shells = [ pkgs.zsh ];
  environment.variables = rec {
    LANG = "en_US.UTF-8";
    LC_ALL = LANG;
    LESSCHARSET = "utf-8";
    EDITOR = "nvim";
  } // gitHooksDisabledEverywhere;
  launchd.user.envVariables = gitHooksDisabledEverywhere;
  system.defaults = import ./darwin.nix { inherit pkgs; };
  environment.systemPackages =
    import ./packages.nix {
      inherit pkgs;
      packages = localSettings.packages;
    }
    ++ [
      tmuxRemux
      tmuxLauncher
      tmuxAttachLatest
    ];

  nixpkgs = {
    config = {
      allowUnfree = true;
      allowBroken = false;
    };
    hostPlatform = localSettings.nix.hostPlatform;
    overlays = localSettings.nix.overlays;
  };

  environment.darwinConfig = "${repoRoot}/config/default.nix";

  networking.applicationFirewall = {
    allowSigned = true;
    allowSignedApp = true;
    blockAllIncoming = false;
    enable = true;
    enableStealthMode = true;
  };
  networking.wakeOnLan.enable = false;
  services.openssh.enable = false;

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    enableBashCompletion = true;
    enableFzfCompletion = true;
    enableFzfGit = true;
    enableFzfHistory = true;
    enableSyntaxHighlighting = true;

    promptInit = ''
      eval "$(${pkgs.starship}/bin/starship init zsh)"
    '';

    interactiveShellInit = ''
      autoload -U up-line-or-beginning-search
      zle -N up-line-or-beginning-search
      bindkey '^[[A' up-line-or-beginning-search

      npm() {
        command node --dns-result-order=ipv4first "$(whence -p npm)" "$@"
      }

      alias tmux-attach-latest=tm

      save_tmux_directory() {
        if [ -n "''${TMUX:-}" ]; then
          tmux run-shell -b '${tmuxRemux}/bin/tmux-remux save --reason=directory-change ${tmuxRemuxBackground}'
        fi
      }
      chpwd_functions+=(save_tmux_directory)

      tmux_attach_latest_hint() {
        precmd_functions=(''${precmd_functions:#tmux_attach_latest_hint})
        if [ -z "''${TMUX:-}" ] && [ -e "''${XDG_DATA_HOME:-$HOME/.local/share}/tmux-remux/state.db" ]; then
          print -r -- "tmux: run tmux-attach-latest"
        fi
      }
      precmd_functions+=(tmux_attach_latest_hint)
    '';
  };

  programs.tmux = {
    enable = true;
    enableMouse = false;
    enableVim = true;
    extraConfig = ''
      set -g @catppuccin_flavor 'mocha'
      set -g @catppuccin_window_status_style "rounded"
      set -g @catppuccin_window_number_position "right"
      set -g @catppuccin_window_current_text "#{b:pane_current_path}"
      set -g @catppuccin_window_text "#{b:pane_current_path}"
      set -g @catppuccin_status_left_separator ""
      set -g @catppuccin_status_right_separator "█"
      set -g @catppuccin_status_fill "icon"
      set -g @catppuccin_status_connect_separator "yes"
      set -g @catppuccin_date_time_text "%Y-%m-%d %H:%M"
      set -g @catppuccin_session_text "#{?client_prefix,#S: prefix,#S: normal}"

      set -g @remux_layout_only 'on'

      set -sg escape-time 0
      set-option -g default-shell "${systemZsh}"
      set-option -g default-command "exec ${systemZsh} -l"
      set-option -g focus-events on

      bind-key '"' split-window -v -c "#{pane_current_path}"
      bind-key % split-window -h -c "#{pane_current_path}"
      bind-key c new-window -c "#{pane_current_path}"

      set -g default-terminal "alacritty"
      set-option -a terminal-overrides ",alacritty:RGB"

      run-shell ${catppuccinTmux}/share/tmux-plugins/catppuccin/catppuccin.tmux

      set -g status-left-length 100
      set -g status-right-length 100
      set -g status-left ""
      set -g status-right "#{E:@catppuccin_status_application}#{E:@catppuccin_status_session}"

      source-file ${tmuxRemuxConfig}
      bind-key C-r display-popup -E -w 90% -h 85% '${tmuxRemux}/bin/tmux-remux pick --kind=snapshot'

      ${lib.concatMapStringsSep "\n" (hook: ''
        set-hook -g ${hook}[100] 'run-shell -b "${tmuxRemux}/bin/tmux-remux save --reason=${hook} ${tmuxRemuxBackground}"'
      '') [
        "session-renamed"
        "session-window-changed"
        "window-renamed"
        "window-layout-changed"
        "window-pane-changed"
        "client-focus-out"
      ]}

      # dev-split: (ctrl-b + ctrl-d) two splits with vim open in big pane
      bind-key C-d split-window -c "#{pane_current_path}" -v -l 13 \; \
        select-pane -T "tests/shell" \; \
        select-pane -t 0 \; \
        send-keys "vim '+Telescope find_files'" 'Enter' \; \

      # git-popup: (ctrl-b + ctrl-g)
      bind-key C-g display-popup -E -d "#{pane_current_path}" -xC -yC -w 80% -h 75% "git status && exec ${systemZsh} -il"
    '';
  };

  # Used for backwards compatibility, please read the changelog before changing.
  # $ darwin-rebuild changelog
  system.stateVersion = 3;

  fonts = {
    packages = [
      pkgs.nerd-fonts.fira-code
    ];
  };

  power = {
    restartAfterFreeze = false;
    sleep = {
      allowSleepByPowerButton = false;
      computer = 15;
      display = 15;
    };
  };
  launchd.user.agents.trackpad-defaults = {
    script = trackpadDefaults;
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = false;
    };
  };
  launchd.user.agents.reset-alacritty-tcc-grants = {
    script = resetAlacrittyTccGrantsOnUpgrade;
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = false;
    };
  };
  launchd.user.agents.enforced-update-warning = {
    script = warnEnforcedUpdate;
    serviceConfig = {
      RunAtLoad = true;
      StartInterval = 7200;
    };
  };
  launchd.user.agents.npm-cache-verify = {
    command = "/bin/sh -c " + lib.escapeShellArg ''
      set -eu
      npm=/run/current-system/sw/bin/npm
      cache=$("$npm" config get cache)
      last_verified=$(/usr/bin/stat -f %m "$cache/_cacache/_lastverified" 2>/dev/null || echo 0)
      now=$(/bin/date +%s)
      if [ "$((now - last_verified))" -ge 604800 ]; then
        exec "$npm" cache verify
      fi
    '';
    serviceConfig = {
      RunAtLoad = true;
      StartCalendarInterval = {
        Minute = 0;
      };
      ProcessType = "Background";
      LowPriorityIO = true;
      StandardOutPath = "${homeDir}/Library/Logs/npm-cache-verify.log";
      StandardErrorPath = "${homeDir}/Library/Logs/npm-cache-verify.log";
    };
  };
  nix.enable = false;
}
