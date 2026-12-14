#!/usr/bin/env bash
# Mock-based tests for tdpctl's state parsing - no hardware needed.
set -u
cd "$(dirname "$0")/.."

pass=0
fail=0
check() { # name expected actual
    if [ "$2" = "$3" ]; then
        pass=$((pass + 1))
        echo "PASS $1"
    else
        fail=$((fail + 1))
        echo "FAIL $1: expected [$2] got [$3]"
    fi
}

mock="$(mktemp -d)"
trap 'rm -rf "$mock"' EXIT
echo 7 > "$mock/min_value"
echo 35 > "$mock/max_value"

json_field() {
    TDPCTL_ASUS_DIR="$mock" ./bin/tdpctl json \
        | python3 -c "import json,sys; j=json.load(sys.stdin); print(eval(sys.argv[1], {}, {'j': j}))" "$1"
}

echo 15 > "$mock/current_value"
check "tdp value" 15 "$(json_field "j['tdp']['value']")"
check "tdp min" 7 "$(json_field "j['tdp']['min']")"
check "tdp max" 35 "$(json_field "j['tdp']['max']")"
check "tdp enabled" True "$(json_field "j['tdp']['enabled']")"
check "tdp backend" asus-armoury "$(json_field "j['tdp']['backend']")"

echo 35 > "$mock/current_value"
check "disabled at max" False "$(json_field "j['tdp']['enabled']")"

# JSON stays valid with no backends at all
if TDPCTL_ASUS_DIR=/nonexistent ./bin/tdpctl json | python3 -m json.tool >/dev/null; then
    pass=$((pass + 1))
    echo "PASS no-backend json"
else
    fail=$((fail + 1))
    echo "FAIL no-backend json"
fi

# Unknown command exits 2
./bin/tdpctl no-such-command >/dev/null 2>&1
check "unknown command exit" 2 "$?"

# Steam config.vdf profile round-trip
steam_cfg="$mock/config.vdf"
cat > "$steam_cfg" <<'EOF'
"InstallConfigStore"
{
	"Software"
	{
		"Valve"
		{
			"Steam"
			{
				"SteamOS"
				{
					"PerformanceProfile"
					{
						"121675982"		"balanced"
					}
				}
			}
		}
	}
}
EOF
check "steam get" balanced "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl steam-get)"
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl steam-set performance
check "steam set" performance "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl steam-get)"
check "steam set keeps key" '1' "$(grep -c '"121675982".*"performance"' "$steam_cfg")"
check "steam backup" 1 "$([ -f "$steam_cfg.tdpctl.bak" ] && echo 1 || echo 0)"

echo
echo "${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ]
