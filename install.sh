#!/usr/bin/env bash
# usage: install.sh [setup|update] [mac|lite]
# lite: the Mac mini agent box. No GUI apps, only what its six projects build with.

MODE=$1
PLATFORM=$2

if [[ $MODE != "setup" ]]; then
    MODE="update"
fi

PLATFORM=${PLATFORM:-mac}

case $PLATFORM in
mac | lite) ;;
*)
    echo "usage: $0 [setup|update] [mac|lite]" >&2
    exit 1
    ;;
esac

echo "mode: $MODE, platform: $PLATFORM"

# ---------------------------------------------------------------- shared mac

# Writes a user default only when it differs, and sets UI_CHANGED so callers restart the Dock once.
# usage: set_default <domain> <key> <type> <value>   (bool values: 1 or 0)
set_default() {
    [[ $(defaults read "$1" "$2" 2>/dev/null) == "$4" ]] && return 0
    local value=$4
    # defaults rejects 1 and 0 for -bool: it only takes true and false.
    if [[ $3 == bool ]]; then value=$([[ $4 == 1 ]] && echo true || echo false); fi
    defaults write "$1" "$2" "-$3" "$value" && UI_CHANGED=1
}

# Less animation and compositing for every Mac. Accessibility keys apply after the next login.
reduce_ui() {
    set_default com.apple.Accessibility DifferentiateWithoutColor int 1
    set_default com.apple.Accessibility ReduceMotionEnabled int 1
    set_default com.apple.universalaccess reduceMotion bool 1
    set_default com.apple.universalaccess reduceTransparency bool 1
    set_default com.apple.dock launchanim bool 0
}

# Homebrew, shell bootstrap files and the SDK pin: identical on both platforms.
mac_base() {
    [[ $MODE == "setup" ]] && /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    # ssh-agent: load keychain keys for non-fish shells too (bash/zsh subprocesses,
    # e.g. Claude Code tool calls, don't source config.fish)
    [[ -f ~/.zshenv ]] || cat > ~/.zshenv <<'EOF'
# Some shells (Rex, ssh) start without the launchd agent socket; read it from launchd.
[ -n "$SSH_AUTH_SOCK" ] || export SSH_AUTH_SOCK=$(launchctl print gui/$(id -u) 2>/dev/null | sed -n 's/.*SSH_AUTH_SOCK => //p' | head -1)
# Load all saved ssh keys
/usr/bin/ssh-add --apple-load-keychain >/dev/null 2>&1
EOF

    [[ -f ~/.bashrc ]] || cat > ~/.bashrc <<'EOF'
# Some shells (Rex, ssh) start without the launchd agent socket; read it from launchd.
[ -n "$SSH_AUTH_SOCK" ] || export SSH_AUTH_SOCK=$(launchctl print gui/$(id -u) 2>/dev/null | sed -n 's/.*SSH_AUTH_SOCK => //p' | head -1)
# Load all saved ssh keys
/usr/bin/ssh-add --apple-load-keychain >/dev/null 2>&1
EOF

    [[ -f ~/.bash_profile ]] || cat > ~/.bash_profile <<'EOF'
[ -f ~/.bashrc ] && source ~/.bashrc
EOF

    [[ -f ~/.ssh/config ]] || (mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat > ~/.ssh/config <<'EOF'
Host *
  AddKeysToAgent yes
  UseKeychain yes

Host github.com
  IdentityFile ~/.ssh/id_ed25519
EOF
    chmod 600 ~/.ssh/config)

    # The Homebrew installer does not add brew to this shell's PATH.
    eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)"

    # xcrun defaults to the newest SDK, which a beta SDK can make newer than the CLT linker supports.
    local sdk="$(xcode-select -p)/SDKs/MacOSX.sdk"
    [[ -d $sdk ]] && export SDKROOT=$sdk

    install_mise

    # Lite drops what it does not install first, so `brew upgrade` skips those packages.
    [[ $PLATFORM == lite ]] && lite_prune

    # Homebrew ships no Intel bottles: every upgrade compiles from source (sdl3, ffmpeg, cmake) for hours.
    # Intel installs only what is missing, and `brew install` leaves installed formulae as they are.
    # Upgrade one by hand with `brew upgrade <name>`.
    if [[ $(uname -m) == x86_64 ]]; then
        export HOMEBREW_NO_INSTALL_UPGRADE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
        brew update
    else
        brew update && brew upgrade
    fi

    reduce_ui
}

# mise comes from its own release binary, not brew: Intel has no mise or llvm bottle, so
# `brew upgrade` compiled llvm from source for hours (mise builds with rust, which needs llvm).
install_mise() {
    export PATH="$HOME/.local/bin:$PATH"
    # Removed first so brew never upgrades it, and so its copy does not shadow ~/.local/bin.
    brew list --formula -1 | grep -qx mise && brew uninstall --formula --ignore-dependencies mise && brew autoremove
    # Intel has no usage bottle: brew builds it with rust, which pulls in llvm. mise needs it only for completions.
    brew list --formula -1 | grep -qx usage && brew uninstall --formula usage && brew autoremove
    if command -v mise >/dev/null 2>&1; then
        mise self-update --yes
    else
        curl -fsSL https://mise.run | sh
    fi
}

# `replace`, unlike `add`, drops a domain removed from this list, so every run converges.
# hostctl edits a copy: it needs no root there, and an unchanged file skips the sudo prompt.
sync_hosts() {
    local new domain
    new=$(mktemp)
    cp /etc/hosts "$new"
    for domain in dashboard wgeasy proxy pihole homeassistant qbittorrent jellyfin kuma dozzle openbao pogo anko; do
        echo "192.168.1.19 $domain.shrtcts.fr"
    done | hostctl replace rpi --host-file "$new" --quiet &&
        { cmp -s "$new" /etc/hosts || sudo cp "$new" /etc/hosts; }
    rm -f "$new"
}

# ---------------------------------------------------------------- mac

mac_pre() {
    mac_base

    # Loads config.mac.toml on top of config.toml. Machine-local (gitignored):
    # the lite mini must not get it, and fish reads it on every shell.
    printf 'env = ["mac"]\n' > ~/.config/mise/miserc.toml

    brew install fish

    # brew taps
    brew tap FelixKratz/formulae
    brew tap nikitabobko/tap

    # GNU coreutils, not the uutils rewrite mise's registry points at.
    # btop stays on brew: the static mise build is less tested against macOS terminfo.
    # Everything else here is a cask, a daemon, or absent from mise's registry.
    brew install coreutils wget fswatch btop \
        ghostty openvpn-connect obsidian font-hack-nerd-font \
        stats felixkratz/formulae/borders nikitabobko/tap/aerospace \
        luarocks mac-cleanup-py mole

    brew install --cask font-lilex-nerd-font font-jetbrains-mono-nerd-font font-fira-mono-nerd-font \
        docker-desktop android-commandlinetools android-platform-tools \
        google-chrome spotify bambu-studio tailscale-app blender
    brew install lua
}

mac_post() {
    # start-at-login only registers the login item once AeroSpace has run.
    open -a AeroSpace

    # last cleanup
    brew update && brew upgrade && brew doctor && brew cleanup

    # mission control https://nikitabobko.github.io/AeroSpace/guide#a-note-on-mission-control
    # killall Dock is disruptive, keep it out of routine updates
    if [[ $MODE == "setup" ]]; then
        defaults write com.apple.dock expose-group-apps -bool true && killall Dock
    fi
}

# ---------------------------------------------------------------- lite

lite_pre() {
    mac_base

    # Lite has no config.mac.toml: keep the full Mac's tool set off the small disk.
    rm -f ~/.config/mise/miserc.toml

    # No window manager, browser or media apps. Rex runs the agent sessions.
    # luarocks and lua serve no-neck-pain.nvim; clang-format serves pgpemu's `make format`.
    # wireguard-tools serves the `vpn` fish function, which no daemon starts anymore.
    # btop is the mini's resource monitor.
    # Tailscale comes from the standalone Tailscale.app, installed by hand: brew's formula compiles Go on Intel.
    # Auto-login starts the app at boot, so the headless mini stays reachable.
    brew install fish coreutils lua luarocks clang-format wireguard-tools btop defaultbrowser

    brew install --cask font-jetbrains-mono-nerd-font \
        android-commandlinetools android-platform-tools

    # mise has no openscad: its registry lacks it and the GitHub tags stop at 2021.01.
    brew install --cask openscad@snapshot

    # The mini has no browser: a no-op BROWSER keeps `claude` login (and gh) from opening one,
    # so they print the URL for the phone. Universal variable: machine-local, not in git.
    fish -c 'test "$BROWSER" = true; or set -Ux BROWSER true'
}

# Removes what an earlier full-Mac install left behind. Each step is a no-op once it is clean.
# The lists mirror the mac_pre packages that lite does not install.
lite_prune() {
    local pkg link formulae casks
    # One brew call per kind: a `brew list` per package costs seconds on every update.
    formulae=" $(brew list --formula -1 | tr '\n' ' ') "
    casks=" $(brew list --cask -1 | tr '\n' ' ') "
    # --force removes every installed version, not only the newest one.
    # gradle and markdownlint-cli moved to mise; their brew copies pull in openjdk and node.
    # rust and shellcheck shadow mise's copies: /usr/local/bin precedes ~/.cargo/bin on PATH.
    for pkg in borders go go@1.26 gradle kubernetes-cli mac-cleanup-py markdownlint-cli mole mosh rust shellcheck tmux; do
        [[ $formulae == *" $pkg "* ]] && brew uninstall --formula --force "$pkg"
    done
    # --zap also deletes app data: Docker images, browser profiles.
    for pkg in aerospace ghostty openvpn-connect obsidian stats docker-desktop google-chrome \
        spotify bambu-studio blender openmtp font-hack-nerd-font font-lilex-nerd-font font-fira-mono-nerd-font; do
        [[ $casks == *" $pkg "* ]] && brew uninstall --cask --zap "$pkg"
    done
    brew tap | grep -qixE 'felixkratz/formulae|nikitabobko/tap' &&
        brew untap felixkratz/formulae nikitabobko/tap 2>/dev/null
    # Drops what the removals above left as orphaned dependencies (llvm@22 came with rust).
    brew autoremove

    # mise prune keeps every version a tracked config still names, and config.mac.toml is
    # still on disk. Untrack it so the prune in the shared section drops the mac-only tools.
    for link in ~/.local/state/mise/tracked-configs/*; do
        [[ $(readlink "$link") == */mise/config.mac.toml ]] && rm "$link"
    done

    # The casks above leave their launchd jobs and login item behind (--zap misses them),
    # and a dead job keeps respawning or failing in the background.
    pkill -x AeroSpace 2>/dev/null
    osascript -e 'tell application "System Events" to if (exists login item "AeroSpace") then delete login item "AeroSpace"' >/dev/null 2>&1
    # mise prune drops QuickAddMenubar, but its ~/Applications bundle and login item stay.
    pkill -x QuickAddMenubar 2>/dev/null
    osascript -e 'tell application "System Events" to if (exists login item "QuickAddMenubar") then delete login item "QuickAddMenubar"' >/dev/null 2>&1
    rm -rf ~/Applications/QuickAddMenubar.app
    for link in ~/Library/LaunchAgents/com.google.* ; do
        [[ -e $link ]] || continue
        launchctl bootout "gui/$(id -u)/$(basename "$link" .plist)" 2>/dev/null
        rm -f "$link"
    done
    for link in com.docker.socket com.docker.vmnetd; do
        [[ -e /Library/LaunchDaemons/$link.plist ]] || continue
        sudo launchctl bootout "system/$link" 2>/dev/null
        sudo rm -f "/Library/LaunchDaemons/$link.plist" "/Library/PrivilegedHelperTools/$link"
    done

    # Generated by the mac setup only.
    rm -f ~/.config/fish/completions/poetry.fish
}

# Writes /Library/LaunchDaemons/<label>.plist and loads it. A daemon with UserName runs at boot
# without a GUI login; a LaunchAgent would wait for one, and the mini boots headless.
# usage: install_daemon <label> <extra plist keys> <program> [args...]
# Reloads only when the plist changed: a reload would kill a running job.
# Runs as the current user; set DAEMON_USER=root for a job that needs root.
install_daemon() {
    local label=$1 extra=$2 plist=/Library/LaunchDaemons/$1.plist args="" arg new
    local user=${DAEMON_USER:-$(id -un)}
    shift 2
    for arg in "$@"; do
        args+="    <string>$arg</string>"$'\n'
    done
    new=$(mktemp)
    cat >"$new" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>UserName</key><string>$user</string>
  <key>EnvironmentVariables</key><dict><key>HOME</key><string>$HOME</string></dict>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/$label.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/$label.log</string>
  <key>ProgramArguments</key>
  <array>
$args  </array>
$extra</dict>
</plist>
EOF
    plutil -lint "$new" >/dev/null || return 1
    if ! sudo cmp -s "$new" "$plist"; then
        sudo install -m 644 -o root -g wheel "$new" "$plist"
        sudo launchctl bootout "system/$label" 2>/dev/null
    fi
    sudo launchctl print "system/$label" >/dev/null 2>&1 || sudo launchctl bootstrap system "$plist"
    rm -f "$new"
}

# The mini runs agents 24/7 with no display: stay awake, recover from power loss, keep
# background work off the 8 GB RAM and 128 GB disk. macOS upgrades can reset pmset: rerun update.
lite_headless() {
    # A desktop needs no disablesleep; that flag targets laptops.
    sudo pmset -a sleep 0 disksleep 0 displaysleep 0 powernap 0 standby 0 \
        autopoweroff 0 hibernatemode 0 womp 1 autorestart 1
    sudo systemsetup -setrestartfreeze on
    # hibernatemode 0 never reads it, and it takes as much disk as RAM.
    sudo rm -f /var/vm/sleepimage

    # An unattended macOS update reboots the box under running agents: update by hand.
    sudo mdutil -a -i off >/dev/null
    sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool false
    sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
    sudo defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" AutoSubmit -bool false

    # Each rustc job is heavy on 8 GB. Only written when absent: cargo config is user-owned.
    [[ -f ~/.cargo/config.toml ]] || {
        mkdir -p ~/.cargo
        printf '[build]\njobs = 2\n' >~/.cargo/config.toml
    }

    # Remote Login is how the phone and laptop reach the mini over the tunnel. Needs Full Disk
    # Access for the terminal on recent macOS, so a failure prints the manual step.
    sudo systemsetup -setremotelogin on ||
        echo "enable Remote Login by hand: System Settings > General > Sharing"
    # Keys only: the mini has no screen to show a brute-force attempt. Skipped without a key,
    # so the hardening cannot lock out the only way in. sshd keeps the first value it reads:
    # 050 sorts before Apple's 100-macos.conf.
    if [[ -s ~/.ssh/authorized_keys ]]; then
        printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' |
            sudo tee /etc/ssh/sshd_config.d/050-headless.conf >/dev/null
    else
        echo "no ~/.ssh/authorized_keys, SSH password login stays on"
    fi

    # Stealth drops LAN probes. Signed software stays allowed: sshd, Tailscale and the
    # notarized Rex server keep their inbound ports, so the remote ways in survive.
    sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on >/dev/null
    sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setstealthmode on >/dev/null

    # On Wi-Fi the mini kept dropping into a failed ad-hoc join while its cable sat unused.
    # Only when the default route runs over a live wired link: a tunnel has no media
    # status, and a mini without a cable keeps its only network.
    local wifi wan
    wifi=$(networksetup -listallhardwareports | awk '/Wi-Fi/{getline; print $2}')
    wan=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')
    if [[ -n $wan && $wan != "$wifi" && $(ifconfig "$wan") == *"status: active"* ]]; then
        networksetup -setairportpower "$wifi" off
    fi

    # After a power loss the mini boots to the login screen: the login keychain stays locked,
    # so claude's token and the ssh keys are unavailable. Auto-login needs FileVault off.
    if [[ $(fdesetup status) == *"is Off"* ]]; then
        [[ $(sudo defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null) == $(id -un) ]] ||
            sudo sysadminctl -autologin set -userName "$(id -un)" -password -
    else
        echo "FileVault is on: after a power loss the mini waits for a login. Turn it off for unattended boots."
    fi

    # The launchd jobs reopen their log on every start, so rotation by newsyslog is safe.
    local label
    for label in rex-server cleandisk; do
        echo "$HOME/Library/Logs/com.shortcuts.$label.log $(id -un):staff 644 3 1024 * Z"
    done | sudo tee /etc/newsyslog.d/com.shortcuts.conf >/dev/null

    # Only Rex terminals have the app bundle on PATH, so an SSH shell (Termius) finds no rex.
    # `Current` follows app updates, so the link never goes stale.
    local rex_app="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
    if [[ -x $rex_app ]]; then
        mkdir -p ~/.local/bin
        ln -sf "$rex_app" ~/.local/bin/rex
    fi

    # `rex server start` is idempotent and detaches, so a server started by hand is left alone.
    # StartInterval makes this job the supervisor: a dead server comes back within a minute.
    # AbandonProcessGroup stops launchd from killing the detached server when this job exits.
    if [[ -x ~/.local/bin/rex ]] || command -v rex >/dev/null 2>&1; then
        install_daemon com.shortcuts.rex-server \
            '  <key>RunAtLoad</key><true/>
  <key>StartInterval</key><integer>60</integer>
  <key>AbandonProcessGroup</key><true/>
' "$(command -v rex || echo ~/.local/bin/rex)" server start
    else
        echo "rex not found, skipping rex server daemon"
    fi

    # Hourly check: an agent build day can fill the disk between two daily runs.
    # cleandisk --auto does nothing above 20 GiB free. A login shell gives it mise's PATH.
    install_daemon com.shortcuts.cleandisk \
        '  <key>StartInterval</key><integer>3600</integer>
  <key>Nice</key><integer>10</integer>
  <key>LowPriorityIO</key><true/>
' "$(command -v fish)" -l -c 'cleandisk --auto'

    # Tailscale replaced the WireGuard tunnel: drop the daemon an earlier run installed.
    sudo launchctl bootout system/com.shortcuts.vpn 2>/dev/null
    sudo rm -f /Library/LaunchDaemons/com.shortcuts.vpn.plist
    # One Space with no automatic reordering: a headless box needs no Mission Control.
    # Extra Spaces already created stay until removed by hand in Mission Control.
    set_default com.apple.spaces spans-displays bool 1
    set_default com.apple.dock mru-spaces bool 0
    if [[ ${UI_CHANGED:-} == 1 ]]; then killall Dock; fi
}

# Brew's chromium cask is disabled (fails Gatekeeper) and mise cannot unpack a dmg, so
# fetch ungoogled-chromium's dmg by hand. Installs once; delete ~/Applications/Chromium.app to upgrade.
lite_browser() {
    local app=~/Applications/Chromium.app dmg url mnt
    if [[ ! -d $app ]]; then
        url=$(gh api repos/ungoogled-software/ungoogled-chromium-macos/releases/latest \
            --jq ".assets[] | select(.name | endswith(\"_$(uname -m)-macos.dmg\")) | .browser_download_url") || return 0
        dmg=$(mktemp -t chromium).dmg
        curl -fsSL -o "$dmg" "$url" && mnt=$(hdiutil attach -nobrowse -readonly "$dmg" | awk -F'\t' 'END{print $NF}') || return 0
        mkdir -p ~/Applications
        cp -R "$mnt/Chromium.app" "$app"
        hdiutil detach -quiet "$mnt"
        rm -f "$dmg"
    fi
    # macOS shows a confirmation dialog when this changes the default; approve it once on screen.
    [[ $(defaultbrowser | grep '^\*') == *chromium* ]] || defaultbrowser chromium
}

lite_post() {
    # The path pgpemu's Makefile sources. ESP-IDF's installer fetches its own cmake,
    # ninja and ccache, so mise does not carry them.
    local idf=~/esp/v5.4.1/esp-idf
    [[ -d $idf ]] || git clone -b v5.4.1 --depth 1 --recursive \
        https://github.com/espressif/esp-idf.git "$idf"
    [[ -d ~/.espressif ]] || "$idf/install.sh" esp32c3

    # radin is a Claude Code plugin: it needs the claude CLI that mise just installed.
    # --yes takes the default package manager for its companions. Setup only: radin updates itself.
    # A failure here must not stop the run.
    if [[ $MODE != "setup" ]]; then
        :
    elif command -v claude >/dev/null 2>&1; then
        # The timestamp query skips the raw.githubusercontent.com cache, which serves a stale script for ~5 min after a push.
        curl -fsSL -H 'Cache-Control: no-cache' "https://raw.githubusercontent.com/shortcuts/radin/main/install.sh?$(date +%s)" |
            bash -s -- --yes || echo "radin install failed, run it again by hand"
    else
        echo "claude CLI not found, skipping radin install"
    fi

    lite_browser
    lite_headless

    # Drops old formula versions, such as the Cellar copy `brew upgrade` leaves behind.
    brew cleanup
    # The default cleanup keeps downloads for 120 days: too long for a 128 GB disk.
    # Skipped under 512 MB, so a routine update does not wipe a cache it will refill.
    # An `if`, not `&&`: a small cache would make this the script's exit status, as the last command.
    if [[ $(du -sk "$(brew --cache)" | cut -f1) -gt 524288 ]]; then brew cleanup --prune=all -s; fi
}

# ---------------------------------------------------------------- shared

"${PLATFORM}_pre"

# gitconfig + claude symlink
if [[ $MODE == "setup" ]]; then
    [[ $PLATFORM == mac ]] && curl -fsSL https://bun.com/install | bash
    cp ~/.config/.gitconfig ~/.gitconfig
    make -C ~/.config symlink
fi

# fish as default shell
if [[ $MODE == "setup" ]]; then
    grep -qxF "$(which fish)" /etc/shells || which fish | sudo tee -a /etc/shells
    chsh -s "$(which fish)" || true
fi

# fish functions do not exist in bash
fish -c fish_update_completions

# languages and CLIs: versions live in mise/config.toml
# upgrade first: `mise install` skips tools that are already installed.
mise upgrade --yes
mise install
mise prune --yes
# Drops dependencies the upgrades above left orphaned.
brew autoremove

# This script runs in bash, which never loads fish/config.fish: put the new tools on PATH.
eval "$(mise env -s bash)"

# The android-commandlinetools cask ships sdkmanager, not an SDK: Gradle fails on the empty
# ANDROID_HOME that fish/config.fish sets. Runs after mise env, since sdkmanager needs mise's java.
# AGP fetches build-tools itself once the licenses are accepted.
if command -v sdkmanager >/dev/null 2>&1; then
    sdk=$HOME/Android/Sdk
    mkdir -p "$sdk"
    yes | sdkmanager --sdk_root="$sdk" --licenses >/dev/null
    sdkmanager --sdk_root="$sdk" "platforms;android-37.0"
    sdkmanager --sdk_root="$sdk" --update
fi

# fff MCP server for Claude Code (user scope, stored in ~/.claude.json)
if ! command -v fff-mcp >/dev/null 2>&1; then
    echo "fff-mcp not found, skipping fff MCP registration"
elif command -v claude >/dev/null 2>&1; then
    claude mcp get fff >/dev/null 2>&1 || claude mcp add --scope user fff -- fff-mcp
else
    echo "claude CLI not found, skipping fff MCP registration"
fi

# The mise-installed claude still records installMethod "native" in ~/.claude.json,
# and /doctor warns when ~/.local/bin/claude is missing.
if command -v claude >/dev/null 2>&1; then
    mkdir -p ~/.local/bin
    ln -sfn "$(mise which claude)" ~/.local/bin/claude
fi

# Third-party skill: .gitignore tracks only skills written here, so install it on each machine.
# The installer links with a relative path that dangles because ~/.claude is itself a symlink.
[[ -d ~/.agents/skills/stageshow ]] || npx --yes skills add benjitaylor/skills --skill stageshow -g -y
ln -sfn ~/.agents/skills/stageshow ~/.claude/skills/stageshow

# Per-account Claude config dirs (~/.claude-a, ~/.claude-b). Runs after the fff MCP
# registration and the jq install so the accounts inherit both. Login stays manual: cc a, cc b.
fish -c 'cc setup'

[[ $PLATFORM == mac ]] && poetry completions fish > ~/.config/fish/completions/poetry.fish

# lang
for rock in luacheck argparse; do
    luarocks show "$rock" >/dev/null 2>&1 || luarocks install "$rock"
done

bob use latest

sync_hosts

"${PLATFORM}_post"
