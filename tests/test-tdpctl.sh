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

# Steam config.vdf TDP keys: enable, update, clear
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-tdp 1 20
check "vdf tdp get" "1 20" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-tdp)"
check "vdf tdp enabled block" 1 "$(grep -c '"TDPLimitEnabled"' "$steam_cfg")"
check "vdf tdp value block" 1 "$(grep -c '"121675982".*"20"' "$steam_cfg")"
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-tdp 1 30
check "vdf tdp update" "1 30" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-tdp)"
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-tdp 0
check "vdf tdp cleared" "0" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-tdp)"
check "vdf tdp blocks removed" 0 "$(grep -c 'TDPLimit' "$steam_cfg")"
check "vdf profile kept" performance "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl steam-get)"
check "vdf braces balanced" "$(grep -c '{' "$steam_cfg")" "$(grep -c '}' "$steam_cfg")"

# GPU clock keys
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-gpu 1 1300
check "vdf gpu get" "1 1300" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-gpu)"
check "vdf gpu enabled block" 1 "$(grep -c 'ManualGPUClockEnabled' "$steam_cfg")"
check "vdf gpu hz block" 1 "$(grep -c 'ManualGPUClockHz' "$steam_cfg")"
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-gpu 0
check "vdf gpu disabled" "0 1300" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-gpu)"

# Charge limit keys (flat under SteamOS)
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-charge 1 45
check "vdf charge get" "1 45" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-charge)"
check "vdf charge enabled flat" 1 "$(grep -c '"ChargeLimitEnabled".*"1"$' "$steam_cfg")"
check "vdf charge value flat" 1 "$(grep -c '"ChargeLimit".*"45"$' "$steam_cfg")"
TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf set-charge 0
check "vdf charge cleared" "0" "$(TDPCTL_STEAM_CONFIG="$steam_cfg" ./bin/tdpctl-vdf get-charge)"
check "vdf charge lines removed" 0 "$(grep -c 'ChargeLimit' "$steam_cfg")"
check "vdf braces still balanced" "$(grep -c '{' "$steam_cfg")" "$(grep -c '}' "$steam_cfg")"

echo
echo "${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ]
