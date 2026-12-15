#!/usr/bin/env bash
# Run from the checkout root. Only modules using the retired libVersion DSL need
# the last compatible Gradle plugins, KSP processor and shared libraries.
set -euo pipefail

compat_ref=afa6a0852c1d899139503dc51b2b3ffccd77c38c
current=()
legacy=()
paths=()
for module in "$@"; do
    [[ "$module" =~ ^:src:[A-Za-z0-9_-]+:[A-Za-z0-9_-]+$ ]] || exit 1
    path="${module#:}"
    path="${path//://}"
    test -f "$path/build.gradle.kts"
    if grep -Eq '^[[:space:]]*libVersion[[:space:]]*=' "$path/build.gradle.kts"; then
        legacy+=("$module:assembleRelease")
        paths+=("$path")
    else
        current+=("$module:assembleRelease")
    fi
done

if (( ${#current[@]} )); then
    ./gradlew "${current[@]}"
fi
if (( ${#legacy[@]} )); then
    echo "Overlay compatibility build ($compat_ref): ${paths[*]}"
    compat=$(mktemp -d "$RUNNER_TEMP/overlay.XXXXXXXX")
    trap 'rm -rf -- "$compat"' EXIT
    git archive "$compat_ref" -- .editorconfig build.gradle.kts settings.gradle.kts gradle.properties \
        gradle gradlew ktlintCodeStyle.xml common compiler core lib lib-multisrc | tar -x -C "$compat"
    # The extension source always comes from this run, never the toolchain commit.
    git archive HEAD -- "${paths[@]}" | tar -x -C "$compat"
    test -s signingkey.jks
    ln -s "$PWD/signingkey.jks" "$compat/signingkey.jks"
    (cd "$compat" && ./gradlew "${legacy[@]}")
    for path in "${paths[@]}"; do
        test -s "$compat/$path/build/keiyoushi-source-info.json"
        mkdir -p "$path/build"
        cp -r "$compat/$path/build/outputs" "$compat/$path/build/keiyoushi-source-info.json" "$path/build/"
    done
fi
