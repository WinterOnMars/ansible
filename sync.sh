#!/bin/bash
# Shared by the CronJob and the Argo CD PostSync Job.
set -euo pipefail

CONFIG=/etc/ldap-sync/config/sync.yaml
WHITELIST=/etc/ldap-sync/config/whitelist.txt

log() { echo "$(date -u +%FT%TZ) $*"; }

log "Groups in whitelist (LDAP UIDs):"
grep -v '^[[:space:]]*$' "$WHITELIST" | sed 's/^/  /'

# `groups sync` with an LDAP source takes LDAP group UIDs (DNs) as whitelist.
log "Syncing LDAP groups"
oc adm groups sync \
  --sync-config="$CONFIG" \
  --whitelist="$WHITELIST" \
  --confirm

if [ "${PRUNE:-true}" != "true" ]; then
  log "Pruning disabled"
  log "Done"
  exit 0
fi

# `prune groups` takes OpenShift group NAMES as whitelist, not LDAP UIDs.
# Translate the whitelisted UIDs to the names of the OpenShift groups the
# sync created, using the openshift.io/ldap.uid annotation it sets on them.
declare -A WANT=()
while read -r uid || [ -n "$uid" ]; do
  uid="${uid%$'\r'}"
  [ -n "$uid" ] && WANT["${uid,,}"]=1     # DN comparison is case-insensitive
done < "$WHITELIST"

PRUNE_LIST=$(mktemp)
trap 'rm -f "$PRUNE_LIST"' EXIT

oc get groups -o jsonpath='{range .items[*]}{.metadata.annotations.openshift\.io/ldap\.uid}{"\t"}{.metadata.name}{"\n"}{end}' \
| while IFS=$'\t' read -r uid name; do
    if [ -n "$uid" ] && [ -n "${WANT[${uid,,}]+x}" ]; then echo "$name"; fi
  done > "$PRUNE_LIST"

if [ ! -s "$PRUNE_LIST" ]; then
  log "No synced OpenShift groups match the whitelist - nothing to prune"
  log "Done"
  exit 0
fi

log "Pruning candidates (OpenShift group names):"
sed 's/^/  /' "$PRUNE_LIST"

log "Pruning groups removed from LDAP"
oc adm prune groups \
  --sync-config="$CONFIG" \
  --whitelist="$PRUNE_LIST" \
  --confirm

log "Done"
