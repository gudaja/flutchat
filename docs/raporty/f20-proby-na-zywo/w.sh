#!/bin/bash
# w.sh PORT CMD key=value ... -> POST do webd
port=$1; cmd=$2; shift 2
python3 - "$port" "$cmd" "$@" <<'EOF'
import json, sys, urllib.request
port, cmd, *kv = sys.argv[1:]
d = {'cmd': cmd}
for a in kv:
    k, v = a.split('=', 1)
    d[k] = int(v[1:]) if v.startswith('#') and v[1:].lstrip('-').isdigit() else v
r = urllib.request.urlopen(urllib.request.Request(f'http://127.0.0.1:{port}', json.dumps(d).encode()), timeout=300)
print(r.read().decode()[:8000])
EOF
