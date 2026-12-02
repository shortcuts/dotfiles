function cleandisk -d "Free disk on the agent mini: caches, tmp, stale worktree builds, toolchains, gradle. --auto: unattended safe subset"
    set -l before (df -k / | awk 'NR==2 {print $4}')
    set -l auto false
    contains -- --auto $argv; and set auto true

    if $auto
        # Caches rebuild slowly on the 8 GB mini: wipe them only when space runs short.
        if test $before -gt 20971520
            echo "skip: more than 20 GiB free"
            return
        end
        # launchd runs this hourly so a fast fill is caught; above 5 GiB one wipe a day keeps caches warm.
        set -l stamp ~/.local/state/cleandisk.stamp
        if test $before -gt 5242880; and test -n "$(find $stamp -mtime -1 2>/dev/null)"
            echo "skip: cleaned less than a day ago"
            return
        end
        # Wiping a cache or a build directory under a running build breaks it.
        # Agents build all day, so below 5 GiB a full disk costs more than a broken build.
        # -f matches the environment too, and every mise shell has gradle on PATH: match the client classes.
        if test $before -gt 5242880
            and begin
                pgrep -xq 'cargo|rustc|brew|mise|npm|pnpm|yarn|bun|uv|pip|go|make|cmake|ninja|clang|cc|ld|zig|swiftc|swift-build|xcodebuild'
                or pgrep -qf 'org\.gradle\.wrapper\.GradleWrapperMain|org\.gradle\.launcher\.GradleMain|idf\.py'
            end
            echo "skip: a build tool is running"
            return
        end
        mkdir -p (dirname $stamp); and touch $stamp
    end

    rmgradle

    # espup reinstalls the ESP toolchain, so the 'esp' rustup entry and ~/.espressif are disposable.
    # The mini builds pgpemu with ESP-IDF's copy, so unattended runs keep it.
    if not $auto
        rm -rf ~/.espressif
        command -q rustup; and rustup toolchain list | string match -q 'esp*'; and rustup toolchain uninstall esp
        # Offline go builds need the module cache, so unattended runs keep it.
        command -q go; and go clean -modcache
    end
    rm -rf ~/.cargo/registry/cache ~/.cargo/registry/src ~/.cargo/git/checkouts

    command -q brew; and begin
        brew cleanup --prune=all -s
        brew autoremove
    end
    command -q mise; and mise prune -y
    command -q npm; and npm cache clean --force
    command -q pnpm; and pnpm store prune
    command -q yarn; and yarn cache clean
    command -q bun; and bun pm cache rm
    command -q uv; and uv cache clean
    command -q pip; and pip cache purge
    command -q go; and go clean -cache -testcache

    # Playwright browsers and other tool caches download again on demand.
    # github-theme keeps a hash file that survives while its compiled files go, so nvim then fails to start.
    find ~/Library/Caches ~/.cache -path ~/.cache/nvim/github-theme -prune -o -type f -atime +7 -delete 2>/dev/null

    for gitdir in (find ~/Documents ~/.config -maxdepth 3 -name .git -type d -prune 2>/dev/null)
        set -l repo (dirname $gitdir)
        # Prune only drops registrations whose directory is gone, so live worktrees stay.
        git -C $repo worktree prune
        # Agents leave worktrees behind; their build output is the bulk. A main checkout idle for 2 days goes too.
        set -l trees (git -C $repo worktree list --porcelain | string replace -rf '^worktree ' '')
        for tree in $trees
            test -z (find $tree \( -path $tree/target -o -path $tree/node_modules \) -prune -o -type f -mtime -2 -print -quit 2>/dev/null); or continue
            rm -rf $tree/target $tree/node_modules
        end
    end

    # $TMPDIR holds per-user scratch; the age filter spares files a running app still uses.
    test -n "$TMPDIR"; and find $TMPDIR -mindepth 1 -mtime +7 -delete 2>/dev/null
    find ~/Library/Logs -type f -mtime +14 -delete 2>/dev/null

    set -l after (df -k / | awk 'NR==2 {print $4}')
    printf 'freed %.1f GiB, %.1f GiB available\n' (math "($after - $before) / 1048576") (math "$after / 1048576")
end
