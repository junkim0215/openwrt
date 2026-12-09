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
			awk -v d=$d '$1 ~ /^(Tx|Rx)(Broad|Multi|Unicast):$/ {sub(":", "", $1); print d "." $1, $2}'
		echo "$d.carrier $(cat /sys/class/net/$d/carrier 2>/dev/null || echo 0)"
	done
	for d in eth0 wan $lans; do
		echo "$d.tx_packets $(cat /sys/class/net/$d/statistics/tx_packets)"
		echo "$d.rx_packets $(cat /sys/class/net/$d/statistics/rx_packets)"
	done
	# The conduit carries the CPU port MIB as s<switch>_p00_<name>.
	ethtool -S eth0 2>/dev/null |
		awk '$1 ~ /^s[0-9]+_p00_(Tx|Rx)(Broad|Multi|Unicast):$/ {sub(":", "", $1); sub(/^s[0-9]+_/, "", $1); print $1, $2}'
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
# directions; a hop that keeps less than 98 % is LOST. Frames that some
# hop drops on purpose do not exist on this path: everything from the
# switch goes to the CPU and back.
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
			hop("switch->PPE", a, b, "p00 tx", "ppe port1 rx")
			hop("PPE->EDMA", b, c, "ppe port1 rx", "ppe port0 tx")
			hop("EDMA->eth0", c ? c : b, e, c ? "ppe port0 tx" : "ppe port1 rx", "eth0 rx")
			f = d["eth0.tx_packets"]
			g = d["ppe.PORT_TX_TX_DROP.port1"]
			h = d["p00_RxUnicast"] + d["p00_RxMulti"] + d["p00_RxBroad"]
			hop("eth0->PPE", f, g, "eth0 tx", "ppe port1 tx")
			hop("PPE->switch", g, h, "ppe port1 tx", "p00 rx")
			for (k in d)
				if ((k ~ /\.drop$/ || k ~ /^ppe\.dropcode\./) && d[k] > 0)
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
