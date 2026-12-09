# SPDX-License-Identifier: GPL-2.0-only
#
# Experimental (be6500-hwoffload): shared helpers of hwoff-h1-log and
# hwoff-ppevlan. Sourced, not run.

dbg=/sys/kernel/debug/qca8386
ppe=/sys/kernel/debug/ppe
lans="lan1 lan2 lan3"

grep -qs ' /sys/kernel/debug ' /proc/mounts ||
	mount -t debugfs none /sys/kernel/debug

# PPE debugfs counters as "key value" lines. Lines of the files look like
# "PORT RX/RX_DROP:   123/0(port=0001)  ..." (continuation lines start
# with blanks), "VLAN RX: 12(vsi=0001)", "CPU CODE: 5(cpucode:97)" and
# "7(port=0001),dropcode:3". Only non-zero counters are printed there.
ppesnap() {
	local f
	for f in port_rx port_tx vlan_rx vlan_tx cpu_code; do
		cat $ppe/$f 2>/dev/null
	done | awk '
		/^[^ ]/ { sec = $0; sub(/:.*/, "", sec); gsub(/[^A-Za-z0-9]+/, "_", sec) }
		{
			line = $0
			if (line ~ /^[^ ]/)
				sub(/^[^:]*:/, "", line)
			n = split(line, t, " ")
			for (i = 1; i <= n; i++) {
				x = t[i]
				if (x ~ /^[0-9]+\/[0-9]+\((port|vsi)=[0-9]+\)$/) {
					split(x, a, /[\/()=]/)
					print "ppe." sec "." a[3] (a[4] + 0), a[1]
					print "ppe." sec "." a[3] (a[4] + 0) ".drop", a[2]
				} else if (x ~ /^[0-9]+\((port|vsi)=[0-9]+\)$/) {
					split(x, a, /[()=]/)
					print "ppe." sec "." a[2] (a[3] + 0), a[1]
				} else if (x ~ /^[0-9]+\(cpucode:[0-9]+\)$/) {
					split(x, a, /[(:)]/)
					print "ppe.cpucode." a[3], a[1]
				} else if (x ~ /^[0-9]+\(port=[0-9]+\),dropcode:[0-9]+$/) {
					split(x, a, /[(=),:]/)
					print "ppe.dropcode.port" (a[3] + 0) "." a[6], a[1]
				}
			}
		}'
}

# One "key value" line per counter used by the verdicts.
snap() {
	local d
	for d in wan $lans; do
		ethtool -S $d 2>/dev/null |
			awk -v d=$d '$1 ~ /^((Tx|Rx)(Broad|Multi|Unicast)|RxTooLong|Filtered):$/ {sub(":", "", $1); print d "." $1, $2}'
		echo "$d.carrier $(cat /sys/class/net/$d/carrier 2>/dev/null || echo 0)"
	done
	for d in eth0 wan $lans; do
		echo "$d.tx_packets $(cat /sys/class/net/$d/statistics/tx_packets)"
		echo "$d.rx_packets $(cat /sys/class/net/$d/statistics/rx_packets)"
	done
	# The conduit carries the CPU port MIB as s<switch>_p00_<name>.
	ethtool -S eth0 2>/dev/null |
		awk '$1 ~ /^s[0-9]+_p00_((Tx|Rx)(Broad|Multi|Unicast)|RxTooLong|Filtered):$/ {sub(":", "", $1); sub(/^s[0-9]+_/, "", $1); print $1, $2}'
	# CPU0 jiffies: total and softirq (7th value of the cpu0 line)
	awk '$1 == "cpu0" {t = 0; for (i = 2; i <= NF; i++) t += $i; print "cpu0.total", t; print "cpu0.softirq", $8}' /proc/stat
	echo "hw.flows $(head -1 $ppe/offload_flows 2>/dev/null | awk '{print $2 + 0}')"
	# Frames the PPE forwarded itself (sum of the flows' hw_packets)
	echo "hw.packets $(awk 'NR > 2 {s += $9} END {print s + 0}' $ppe/offload_flows 2>/dev/null)"
	echo "ct.offload $(grep -c '\[OFFLOAD\]' /proc/net/nf_conntrack 2>/dev/null)"
	echo "ct.hw_offload $(grep -c '\[HW_OFFLOAD\]' /proc/net/nf_conntrack 2>/dev/null)"
	echo "dsa.decode_fail $(dmesg | grep -c "Couldn't decode source port")"
	ppesnap
}

# delta <before> <after>: "key before after delta"
delta() {
	awk 'NR == FNR {a[$1] = $2; next} {print $1, a[$1] + 0, $2, $2 - a[$1]}' "$1" "$2"
}

# lossverdict <delta file>: follow the frames hop by hop in both
# directions; a hop that keeps less than 98 % is LOST. Without hardware
# flows everything from the switch goes to the CPU and back; frames of
# hardware flows (hw.packets, the flows' own counters) leave PPE port 1
# again without the CPU and are added on the PPE hops.
lossverdict() {
	awk '
		{d[$1] = $4}
		function hop(name, from, to, fn, tn) {
			if (from < 1000) {
				printf "loss: %s: %s +%d, too little traffic, not judged\n", name, fn, from
				return
			}
			if (to == 0) {
				printf "loss: %s: %s +%d, %s +0 (counter not shown or all LOST)\n", name, fn, from, tn
				return
			}
			printf "loss: %s: %s +%d -> %s +%d (%d%%) %s\n", name, fn, from, tn, to,
				to * 100 / from, (to * 100 >= from * 98) ? "ok" : "LOST"
		}
		END {
			a = d["p00_TxUnicast"] + d["p00_TxMulti"] + d["p00_TxBroad"]
			b = d["ppe.PORT_RX_RX_DROP.port1"]
			c = d["ppe.PORT_TX_TX_DROP.port0"]
			e = d["eth0.rx_packets"]
			hw = d["hw.packets"] > 0 ? d["hw.packets"] : 0
			if (hw)
				printf "loss: hardware flows forwarded +%d frames in the window\n", hw
			hop("switch->PPE", a, b, "p00 tx", "ppe port1 rx")
			hop("PPE->EDMA+hw", b, c + hw, "ppe port1 rx", "ppe port0 tx + hw")
			hop("EDMA->eth0", c ? c : b - hw, e, c ? "ppe port0 tx" : "ppe port1 rx - hw", "eth0 rx")
			f = d["eth0.tx_packets"]
			g = d["ppe.PORT_TX_TX_DROP.port1"]
			h = d["p00_RxUnicast"] + d["p00_RxMulti"] + d["p00_RxBroad"]
			hop("eth0->PPE", f, g - hw, "eth0 tx", "ppe port1 tx - hw")
			hop("PPE->switch", g, h, "ppe port1 tx", "p00 rx")
			# Drop code 0 counts every frame that was not dropped
			# (h2: equal to the passed frames), so it is no loss.
			for (k in d)
				if (k ~ /^ppe\.dropcode\..*\.0$/ && d[k] > 0)
					printf "info: %s +%d (passed, not a drop)\n", k, d[k]
				else if ((k ~ /\.drop$/ || k ~ /^ppe\.dropcode\./) && d[k] > 0)
					printf "loss: drop counter %s +%d\n", k, d[k]
			if (d["dsa.decode_fail"] > 0)
				printf "loss: tag_8021q could not decode +%d frames\n", d["dsa.decode_fail"]
			for (k in d)
				if (k ~ /^ppe\.cpucode\./ && d[k] > 0)
					printf "cpucode: %s +%d\n", k, d[k]
			printf "rules: VLAN RX vsi1 +%d, vsi2 +%d, vsi3 +%d, vsi4 +%d\n",
				d["ppe.VLAN_RX.vsi1"], d["ppe.VLAN_RX.vsi2"],
				d["ppe.VLAN_RX.vsi3"], d["ppe.VLAN_RX.vsi4"]
		}' "$1"
}

# tagverdict <delta file>: what left the switch ports while hardware
# flows ran. A routed frame with a wrong tag goes back to the LAN
# ports (tag kept) or is too long / filtered on the CPU port (double
# tag, VID not in the VLAN table).
tagverdict() {
	awk -v lans="$lans" '
		{d[$1] = $4; v[$1] = $3}
		END {
			split(lans, l, " ")
			lt = 0
			for (i in l) lt += d[l[i] ".TxUnicast"]
			printf "tag: p00 rx +%d, wan port tx +%d, lan ports tx +%d\n",
				d["p00_RxUnicast"], d["wan.TxUnicast"], lt
			printf "tag: p00 RxTooLong +%d, Filtered +%d -> %s\n",
				d["p00_RxTooLong"], d["p00_Filtered"],
				(d["p00_RxTooLong"] + d["p00_Filtered"] > 0) ? "CHECK (double tag or VID not in the VTU)" : "ok"
			if (d["cpu0.total"] > 0)
				printf "cpu0: softirq %d%% over the window\n",
					d["cpu0.softirq"] * 100 / d["cpu0.total"]
			printf "hw: flows now %d (%+d)\n", v["hw.flows"], d["hw.flows"]
		}' "$1"
}
