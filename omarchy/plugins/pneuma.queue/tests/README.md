# queue.sh request tests

Run a suite from anywhere: `bash tests/hosts.sh` (also `headers.sh`, `dry.sh`, `contract.sh`);
each exits 1 on any FAIL.

Needs hq installed at `~/.local/bin/hq` (each suite starts its own `hq dash serve` on a temp
state dir), `python3`, `curl`, `jq`, and for `hosts.sh` `unshare` with user namespaces.
