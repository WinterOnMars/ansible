#!/bin/bash
# Shared by the CronJob and the Argo CD PostSync Job.
set -euo pipefail

CONFIG=/etc/ldap-sync/config/sync.yaml
WHITELIST=/etc/ldap-sync/config/whitelist.txt

echo "$(date -u +%FT%TZ) Groups in whitelist:"
grep -v '^[[:space:]]*$' "$WHITELIST" | sed 's/^/  /'

echo "$(date -u +%FT%TZ) Syncing LDAP groups"
oc adm groups sync \
  --sync-config="$CONFIG" \
  --whitelist="$WHITELIST" \
  --confirm

if [ "${PRUNE:-true}" = "true" ]; then
  echo "$(date -u +%FT%TZ) Pruning groups removed from LDAP"
  oc adm prune groups \
    --sync-config="$CONFIG" \
    --whitelist="$WHITELIST" \
    --confirm
fi

echo "$(date -u +%FT%TZ) Done"
