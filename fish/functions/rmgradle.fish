function rmgradle
    # An idle daemon keeps handles on the caches below; the next build starts a fresh one.
    pkill -f 'org\.gradle\.launcher\.daemon\.bootstrap\.GradleDaemon|KotlinCompileDaemon'
    rm -rf ~/.gradle/caches
    rm -rf ~/.gradle/.tmp
    rm -rf ~/.gradle/daemon
    rm -rf ~/.gradle/configuration-cache
    rm -rf ~/.gradle/kotlin-profile
    rm -rf ~/.gradle/native
    rm -rf ~/.konan

    # Every Gradle root, worktrees included: agents add projects and worktrees faster than a fixed list.
    for settings in (find ~/Documents -maxdepth 5 \( -name node_modules -o -name target -o -name build -o -name .git \) -prune -o -name 'settings.gradle*' -print 2>/dev/null)
        find (dirname $settings) \( -name build -o -name .gradle -o -name .kotlin \) -type d -not -path "*/.git/*" -prune -exec rm -rf {} +
    end
end
