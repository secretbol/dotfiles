#!/usr/bin/env bash
usage() {
    echo "Apple Intelligence on-device model from the command line, with an OpenAI-compatible server"

    # shellcheck disable=1004,2016
    echo '
              __      _
  __ _ _ __  / _| ___| |
 / _` | |_ \| |_ / _ \ |
| (_| | |_) |  _|  __/ |
 \__,_| .__/|_|  \___|_|
      |_|
    '
}

main_pacman() {
    return 1
}

main_xbps() {
    return 1
}

main_apt() {
    return 1
}

main_pkg() {
    return 1
}

# apfel uses Apple's FoundationModels framework: Apple silicon, macOS 26 or newer
main_brew() {
    require_brew apfel
}

main() {
    # The server is what opencode talks to (http://127.0.0.1:11434/v1).
    # A hand-started `apfel --serve` already holds the port; a second one
    # from brew services could not bind it.
    if lsof -nP -iTCP:11434 -sTCP:LISTEN >/dev/null 2>&1; then
        msg "port 11434 is already served, not starting the apfel service" "notice"
    elif ! brew services start apfel; then
        msg "could not start the apfel service, run apfel --serve by hand" "warn"
    fi

    ok "apfel" "OpenAI-compatible server on http://127.0.0.1:11434/v1"
}
