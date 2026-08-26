#!/usr/bin/bash

set -eoux pipefail

find /boot/ -maxdepth 1 -mindepth 1 -exec rm -fr {} \; || true
find /tmp/* -maxdepth 0 -type d \! -name rpms -exec rm -fr {} \; || true
find /var/* -maxdepth 0 -type d \! -name cache -exec rm -fr {} \;
find /var/cache/* -maxdepth 0 -type d \! -name libdnf5 \! -name rpm-ostree -exec rm -fr {} \;

# Make ublue-os-signing's policy authoritative for uCore after this stage's
# package work; containers-common can otherwise replace it during the build.
policy_source=/usr/share/ublue-os/signing/usr/etc/containers/policy.json
test -f "$policy_source"
rm -f /etc/containers/policy.json
install -Dpm 0644 "$policy_source" /etc/containers/policy.json
jq -e '.transports.docker["ghcr.io/ublue-os"] | any(.type == "sigstoreSigned")' \
    /etc/containers/policy.json >/dev/null

# rpmdb access during the build leaves SQLite WAL scratch sidecars behind.
# Shipped in the image, any rpmdb open on a host with layered packages rewrites
# the -shm file in place through ostree's checkout hardlinks, corrupting the
# repo content object and failing `ostree fsck`. Fold any pending WAL content
# back into rpmdb.sqlite, then drop the sidecars.
rpmdb_path=$(rpm -E '%_dbpath')
if [[ -s "${rpmdb_path}/rpmdb.sqlite-wal" ]]; then
    rpmdb --rebuilddb
fi
rm -f "${rpmdb_path}"/rpmdb.sqlite-{shm,wal}
test -s "${rpmdb_path}/rpmdb.sqlite"

# this currently fails on /usr/etc and /var/cache
#bootc container lint
ostree container commit
mkdir -p /var/tmp \
&& chmod -R 1777 /var/tmp
