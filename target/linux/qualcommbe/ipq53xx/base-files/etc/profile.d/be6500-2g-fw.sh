# Xiaomi BE6500: at an interactive login, say when the 2.4 GHz firmware
# is missing. Prints nothing for scp or "ssh host cmd".
case "$-" in
*i*)
	[ "$(cat /tmp/sysinfo/board_name 2>/dev/null)" = "xiaomi,be6500" ] &&
	[ ! -e /lib/firmware/ath12k/IPQ5332/hw1.0/q6_fw0.mdt ] &&
		printf '%s\n' \
			"2.4 GHz Wi-Fi is disabled: its firmware is not installed." \
			"Connect the router to the internet, then run:  be6500-fetch-2g-fw"
	;;
esac
