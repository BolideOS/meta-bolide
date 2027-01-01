# Notes for agents working on meta-bolide

Battery life comes first on this watch, and `bolide-powerd` owns all power
policy. Read its `AGENTS.md` first:
https://github.com/BolideOS/bolide-powerd/blob/main/AGENTS.md

Do not add a unit that runs all the time, polls or turns a radio on. Phone sync
is done by `bolide-syncd`, which only powerd starts. `asteroid-btsyncd` is masked
on purpose; leave it so. `bolide-bt-address` gives the watch a fixed Bluetooth
address, without which phones would have to pair again.
