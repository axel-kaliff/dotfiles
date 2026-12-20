status is-interactive; or return

test -n "$REALM_HOME"; or set -g REALM_HOME "$HOME/.config/terminal-realms"
set -gx REALM_HOME "$REALM_HOME"
set -gx REALM bonfire
# Skies pane weather location; without these it geolocates by IP (ipinfo.io).
set -gx REALM_PLACE Stockholm
set -gx REALM_LAT 59.3293
set -gx REALM_LON 18.0686
set -g REALM_DIR "$REALM_HOME/realms/bonfire"

function wizseb
    switch "$argv[1]"
        case ''
            echo "This window: $REALM"
            echo 'Commands: wizseb open | join | close'
        case open
            if test -n "$ZELLIJ"
                echo 'Already inside Zellij. Leave it first (Ctrl+q).'
                return 1
            end
            if not command -q zellij
                echo 'Zellij is not installed (brew install zellij).'
                return 1
            end
            for i in (seq 30)
                zellij delete-session realm-bonfire --force >/dev/null 2>&1
                zellij list-sessions --no-formatting 2>/dev/null | string match -rq '^realm-bonfire( |$)'; or break
                sleep 0.2
            end
            zellij --new-session-with-layout "$REALM_DIR/layout.kdl" --session realm-bonfire
        case join
            zellij attach realm-bonfire
        case close
            zellij delete-session realm-bonfire --force >/dev/null 2>&1
            return 0
        case '*'
            echo "Unknown command '$argv[1]'. Type: wizseb"
            return 1
    end
end
