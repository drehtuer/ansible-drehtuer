#!/usr/bin/env bash
#
# Driver for the `nyarlathotep` deployment-test machine.
#
# Every subcommand is safe to re-run. Anything that could leave the
# machine unreachable exits with STATUS_NEEDS_HUMAN (10) and prints a
# banner saying so, because this box has no remote console: if it does
# not come back over SSH, only physical access recovers it.

set -euo pipefail

# Which test host to act on. The VM is the default: it resets in
# seconds and has a console, so nothing done to it is unrecoverable.
# The physical machine is kept for what a VM cannot show - real
# hardware, real firmware, a real NIC.
TARGET="${LAB_TARGET:-vm}"
case "$TARGET" in
  vm)
    HOST=yuggoth
    # Loopback, via the port forward in ~/.ssh/config.
    IP=127.0.0.1
    ;;
  metal)
    HOST=nyarlathotep
    IP=192.168.89.41
    ;;
  *) printf 'LAB_TARGET must be "vm" or "metal", not "%s"\n' "$TARGET" >&2; exit 1 ;;
esac
HOST="${LAB_HOST:-$HOST}"
IP="${LAB_IP:-$IP}"

VG=ubuntu-vg
LV=ubuntu-lv
SNAP=ubuntu-lv-baseline
# Sized to the full origin, so the snapshot can never overflow and
# invalidate itself no matter how much a deploy rewrites. The volume
# group has ~829G free, so this costs nothing that matters.
SNAP_SIZE=100G
BOOT_BACKUP=/var/backups/boot-baseline.tar.gz

REPO_ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
# One inventory, several groups. Every playbook is `hosts: all`, so
# the group selected above is what keeps a deploy off carcosa.
INVENTORY=inventories/machines.yml

# Reboots on this hardware take ~90s; a merge-on-boot adds to that.
BOOT_TIMEOUT=420

STATUS_NEEDS_HUMAN=10

# Playbooks in dependency order. `system`/`apt`/`users` first (the apt
# role is the only one that refreshes the cache, and users installs
# the key sshd then locks the door with), TLS consumers last.
PLAYBOOKS=(
  system apt users sshd time cron firewall fail2ban
  dns wireguard database docker http cloud mail imap spam
  # Reads the log nginx has been writing since `http` ran, and is
  # served through a vhost whose name has to be on the seeded
  # certificate - so `seed-certs` has to have covered `weblog`.
  analytics
  # Needs nginx and the seeded certificate (`git` is on it), PostgreSQL
  # from `database`, and the unbound override from `dns`.
  forgejo
  # The same, plus Docker for its web interface and Forgejo itself.
  artifact_keeper
  # Docker, nginx, the seeded certificate and the unbound override. The
  # slicer may use 4 GB: create the guest with LAB_VM_MEM=10240 to slice.
  bambuddy
  # Registers with that Forgejo. Its jobs reach the forge at the tunnel
  # address, which exists once `wireguard` has run.
  forgejo_runner
  # Last: it delivers its alerts through the local Postfix, so mail
  # has to exist before the alert path can be shown to work.
  monitoring
)

# Units each role is expected to leave running, checked by `verify`.
VERIFY_UNITS=(ssh cron ntpsec fail2ban nginx postgresql redis-server unbound docker postfix dovecot rspamd
              prometheus prometheus-alertmanager prometheus-node-exporter)
# "port:address-fragment" - loopback-only services must NOT be on 0.0.0.0.
# 4190 is ManageSieve, which is public in the same sense as 993: the
# listener inherits dovecot's global `listen`, and roles/firewall is
# what decides who reaches it - it opens 993 and not this.
VERIFY_LISTEN=(22 25 80 443 587 993 4190)
# 9090/9093/9100 are roles/monitoring, 3000 is its Grafana container -
# on host networking, so it binds the host's own loopback and `ss` sees
# it like any other local service. Note what is deliberately absent:
# 9094, Alertmanager's HA gossip listener, which it opens on every
# interface unless --cluster.listen-address is emptied.
VERIFY_LOOPBACK=(5432 6379 53 9090 9093 9100 3000)

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32mok\033[0m   %s\n' "$*"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$*"; }

# Loud on purpose: the caller is expected to stop and tell the user.
needs_human() {
  printf '\n\033[1;31m'
  printf '=========================================================\n'
  printf ' INTERVENTION NEEDED on %s (%s)\n' "$HOST" "$IP"
  printf '=========================================================\n'
  printf '\033[0m%s\n\n' "$1"
  printf 'This machine has no remote console. If it is not reachable\n'
  printf 'over SSH, recovering it needs physical access:\n'
  printf '  - screen + keyboard, or\n'
  printf '  - boot media to repair or reinstall.\n\n'
  exit "$STATUS_NEEDS_HUMAN"
}

# Multiplexed on purpose. Opening a fresh connection per check made
# this box stop accepting SSH for about a minute part-way through a
# `verify` run - not fail2ban (zero bans recorded) and not OpenSSH's
# per-source penalties (9.6 predates them), so the exact limit was
# never pinned down. Reusing one session sidesteps it entirely and is
# faster anyway.
SSH_MUX=(-o ControlMaster=auto -o "ControlPath=/tmp/.lab-%C" -o ControlPersist=60)
sshq() { ssh -o ConnectTimeout=10 -o BatchMode=yes "${SSH_MUX[@]}" "$HOST" "$@"; }

# Public half of the key ssh logs in to $HOST with: the first
# IdentityFile of its Host block in ~/.ssh/config. The key files have
# opaque names (the dotfiles repo hides what each key is for), so never
# name one here - always go through the alias. Prints nothing and
# fails if that file is missing.
host_pubkey() {
  local f
  f="$(ssh -G "$HOST" 2>/dev/null | awk '$1 == "identityfile" { print $2; exit }')"
  f="${f/#\~/$HOME}"
  [[ -r "$f" ]] && ssh-keygen -y -f "$f" 2>/dev/null
}

# The LVM snapshot dance exists because the physical machine cannot be
# reset any other way. The VM has qcow2 overlays instead.
metal_only() {
  [[ "$TARGET" == "metal" ]] || {
    printf '\n"%s" applies to the physical machine only.\n' "$1"
    printf 'For the VM use: .claude/skills/testlab/vm.sh %s\n\n' "$2"
    exit 1
  }
}

require_up() {
  # Skipped for the VM: its address is loopback, so ICMP always
  # succeeds whether or not the guest is running. SSH is the real test.
  [[ "$TARGET" == "vm" ]] || ping -c 1 -W 2 "$IP" >/dev/null 2>&1 ||
    needs_human "$IP does not answer ICMP. The machine is powered off, has lost its network link, or changed address."
  sshq true >/dev/null 2>&1 ||
    needs_human "$IP answers ping but SSH does not accept our key. sshd is down, or the users role removed the key. (A changed *host* key cannot cause this: ~/.ssh/config sets StrictHostKeyChecking no for this host.)"
}

wait_for_boot() {
  local deadline=$((SECONDS + BOOT_TIMEOUT))
  info "waiting up to ${BOOT_TIMEOUT}s for $HOST to come back"
  # It has to go away first, otherwise we race the shutdown and
  # report success against the session that is about to die.
  while ping -c 1 -W 1 "$IP" >/dev/null 2>&1; do
    ((SECONDS < deadline)) || break
    sleep 2
  done
  while ((SECONDS < deadline)); do
    if sshq true >/dev/null 2>&1; then
      ok "back after ~$((BOOT_TIMEOUT - (deadline - SECONDS)))s"
      return 0
    fi
    sleep 5
  done
  needs_human "The machine did not come back within ${BOOT_TIMEOUT}s of the reboot. It may be sitting at a boot prompt, have failed an fsck, or failed to complete the snapshot merge."
}

cmd_check() {
  say "Reachability"
  if ping -c 2 -W 2 "$IP" >/dev/null 2>&1; then ok "ping $IP"; else
    needs_human "$IP does not answer ICMP."
  fi
  if sshq true >/dev/null 2>&1; then ok "ssh $HOST"; else
    needs_human "SSH to $HOST failed even though it answers ping."
  fi
  if sshq 'sudo -n true' >/dev/null 2>&1; then ok "passwordless sudo"; else
    needs_human "sudo on $HOST wants a password. The users role grants %sudo NOPASSWD; without it Ansible cannot escalate."
  fi

  say "Machine"
  # A quoted heredoc, so the remote shell is the one that expands it.
  local machine
  machine="$(cat <<'EOF'
echo "  $(. /etc/os-release; echo "$PRETTY_NAME")  kernel $(uname -r)"
        echo "  virt: $(systemd-detect-virt || true)   uptime:$(uptime -p | sed s/up//)"
EOF
)"
  sshq "$machine"

  say "Rollback"
  if [[ "$TARGET" == "metal" ]]; then
    sshq "sudo vgs --noheadings -o vg_name,vg_free ${VG} | sed 's/^/  vg /'
          sudo lvs --noheadings -o lv_name,lv_size,origin,snap_percent ${VG} | sed 's/^/  lv /'"
    if sshq "sudo lvs ${VG}/${SNAP} >/dev/null 2>&1"; then
      ok "baseline snapshot ${VG}/${SNAP} exists - 'lab.sh reset' can roll back"
    else
      bad "no baseline snapshot - 'lab.sh reset' cannot work until 'lab.sh snapshot' runs"
    fi
    if sshq "test -f ${BOOT_BACKUP}"; then ok "/boot baseline archive present"; else
      bad "no /boot archive at ${BOOT_BACKUP}"
    fi
  else
    # The guest has no LVM and needs none: its disk is a qcow2 overlay
    # on an untouched base image, so rollback is 'vm.sh reset'.
    ok "qcow2 overlay - 'vm.sh reset' restores a pristine image in seconds"
    info "snapshots: $(.claude/skills/testlab/vm.sh status 2>/dev/null | grep -c '^  snap ') named"
  fi

  say "Lockout guards"
  local key
  key="$(host_pubkey | awk '{print $2}')"
  # An empty key would make both grep -F checks below pass.
  [[ -n "$key" ]] || { bad "no readable IdentityFile for Host ${HOST} in ~/.ssh/config - cannot check our key"; exit 1; }
  if sshq "grep -qF '${key}' ~/.ssh/authorized_keys"; then
    ok "our public key is in authorized_keys"
  else
    bad "our key is NOT in authorized_keys - running the users role would lock this session out"
  fi
  if grep -qF "$key" "${REPO_ROOT}/inventories/group_vars/testlab/users.yml" 2>/dev/null; then
    ok "our public key is in the testlab inventory"
  else
    needs_human "inventories/group_vars/testlab/users.yml does not carry our public key. The users role sets authorized_keys authoritatively (authorized_keys_exclusive), so deploying it would remove our key and lock us out permanently."
  fi
}

cmd_snapshot() {
  metal_only snapshot snapshot
  require_up
  if sshq "sudo lvs ${VG}/${SNAP} >/dev/null 2>&1"; then
    if [[ "${1:-}" != "--force" ]]; then
      info "baseline already exists; pass --force to replace it with the current state"
      return 0
    fi
    say "Removing the old baseline"
    sshq "sudo lvremove -y ${VG}/${SNAP}"
  fi

  # The /boot archive is written BEFORE the snapshot on purpose, so it
  # is part of the baseline and survives every rollback. /boot is a
  # separate partition and is not covered by the LV snapshot.
  say "Archiving /boot"
  sshq "sudo tar czf ${BOOT_BACKUP} -C / boot && sudo ls -lh ${BOOT_BACKUP}"

  say "Creating baseline snapshot ${VG}/${SNAP}"
  sshq "sudo lvcreate -s -n ${SNAP} -L ${SNAP_SIZE} /dev/${VG}/${LV}"
  ok "baseline taken - this is the state 'lab.sh reset' returns to"
}

cmd_reset() {
  metal_only reset reset
  require_up
  sshq "sudo lvs ${VG}/${SNAP} >/dev/null 2>&1" ||
    needs_human "There is no ${VG}/${SNAP} to roll back to. Run 'lab.sh snapshot' while the machine is in the state you want as the baseline."

  say "Rolling back to the baseline"
  # Root is mounted, so the merge cannot run now; LVM schedules it for
  # the next activation and it completes during boot.
  sshq "sudo lvconvert --merge /dev/${VG}/${SNAP}" ||
    needs_human "lvconvert --merge failed. The machine is still running the current state; do not reboot until this is understood."
  info "merge scheduled for next boot"

  # /boot is restored before the reboot, not after: rolling root back
  # under a newer kernel leaves /lib/modules without that kernel's
  # modules, and the machine may not boot at all.
  say "Restoring /boot from the baseline archive"
  sshq "sudo tar xzf ${BOOT_BACKUP} -C /" ||
    needs_human "Restoring ${BOOT_BACKUP} failed while a snapshot merge is already scheduled. Do NOT reboot: /boot and the pending root state disagree."

  say "Rebooting"
  sshq "sudo systemctl reboot" || true
  wait_for_boot

  # A merge consumes the snapshot, so the baseline has to be retaken
  # or the next reset would have nothing to roll back to.
  say "Re-taking the baseline"
  sshq "sudo lvs ${VG}/${SNAP} >/dev/null 2>&1" &&
    needs_human "The snapshot still exists after the reboot, which means the merge did not complete. The machine is in an undefined state between baseline and current."
  sshq "sudo lvcreate -s -n ${SNAP} -L ${SNAP_SIZE} /dev/${VG}/${LV}"
  ok "machine is back at the baseline, snapshot re-armed"
}

# certbot cannot work here: the machine is LAN-only, so Let's Encrypt
# can never reach it for the HTTP-01 challenge. Seeding a certificate
# with exactly the names the http role computes makes its SAN
# comparison find nothing to do, so the role converges and every TLS
# consumer (nginx, postfix, dovecot) gets a usable certificate.
#
# It is signed by a throwaway CA the host itself trusts, not
# self-signed: Nextcloud's push daemon verifies TLS with rustls, which
# refuses a CA certificate presented as a server's own, and roles/cloud
# fails the run when the daemon's self-test does.
cmd_seed_certs() {
  require_up
  cd "$REPO_ROOT"
  say "Working out which names the certificate needs"
  # The expression is copied verbatim from the "Build the list of
  # names the certificate has to cover" task in roles/http. It has to
  # stay identical: the point is to produce exactly the SAN set the
  # role will compare against, so that certbot is never reached.
  # `ansible-inventory --host` cannot be used here - it dumps raw
  # vars without templating, so http.domains comes back as literal
  # Jinja.
  local expr names fqdn lineage
  expr="{{ ([hostname_fqdn] + (http.domains | list)
            + (http.domains | product(http.letsencrypt.subdomains)
               | map('reverse') | map('join', '.') | list))
           | unique | sort | join(',DNS:') }}"
  names="DNS:$(ansible -i "$INVENTORY" "$HOST" -m debug -a "msg=${expr}" 2>/dev/null |
    sed -n 's/.*"msg": "\(.*\)".*/\1/p')"
  [[ "$names" != "DNS:" ]] || needs_human "Could not derive the certificate names from $INVENTORY."
  info "$names"

  fqdn="$(ansible -i "$INVENTORY" "$HOST" -m debug -a 'msg={{ hostname_fqdn }}' 2>/dev/null |
    sed -n 's/.*"msg": "\(.*\)".*/\1/p')"
  lineage="/etc/letsencrypt/live/${fqdn}"

  say "Writing a certificate signed by a throwaway CA to ${lineage}"
  # The CA's key signs this one certificate and goes with the temporary
  # directory: the host trusts this CA, so a kept key would be a
  # credential. Seeding again therefore makes a new CA, and --fresh
  # drops the previous one from the trust store.
  sshq "sudo bash -s -- '${fqdn}' '${names}' '${lineage}'" <<'REMOTE' || {
set -euo pipefail
fqdn="$1"; names="$2"; lineage="$3"
umask 077
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
openssl req -x509 -newkey rsa:3072 -nodes -days 3650 \
  -subj "/CN=Throwaway lab CA of ${fqdn}" \
  -addext 'basicConstraints=critical,CA:TRUE' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign' \
  -keyout ca.key -out chain.pem 2>/dev/null
openssl req -new -newkey rsa:3072 -nodes -subj "/CN=${fqdn}" \
  -keyout privkey.pem -out leaf.csr 2>/dev/null
cat > leaf.ext <<EXT
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=${names}
EXT
openssl x509 -req -in leaf.csr -CA chain.pem -CAkey ca.key \
  -days 3650 -extfile leaf.ext -out cert.pem 2>/dev/null
cat cert.pem chain.pem > fullchain.pem

install -D -m 644 chain.pem /usr/local/share/ca-certificates/lab-ca.crt
update-ca-certificates --fresh >/dev/null
mkdir -p "$lineage"
install -m 644 cert.pem chain.pem fullchain.pem "$lineage"
install -m 600 privkey.pem "$lineage"
# Against the system trust store, which is what the clients use.
openssl verify -purpose sslserver "${lineage}/cert.pem"
openssl x509 -in "${lineage}/cert.pem" -noout -ext subjectAltName | tail -1
REMOTE
    bad "seeding the certificate failed"
    return 1
  }
  ok "seeded - the http role's SAN comparison will now skip certbot"
}

# What roles/backup copies to in the lab: an account on the guest that
# can do SFTP and nothing else, in place of production's storage box.
# The key is the public half of backup.offsite.private_key in
# inventories/group_vars/testlab/backup.yml - change both together.
OFFSITE_USER=labbox
OFFSITE_KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEnyunoy1iJq//6/hpkO26U6MEeqwiqhfKYtGp+5G+lK'
cmd_seed_offsite() {
  require_up
  say "Creating the SFTP account ${OFFSITE_USER}"
  sshq "sudo bash -s -- '${OFFSITE_USER}' '${OFFSITE_KEY}'" <<'REMOTE'
set -euo pipefail
user="$1"; key="$2"; home="/srv/${user}"
id "$user" >/dev/null 2>&1 \
  || useradd --system --create-home --home-dir "$home" --shell /bin/sh "$user"
install -d -m 700 -o "$user" "$home" "$home/.ssh"
printf 'restrict,command="internal-sftp" %s\n' "$key" > "$home/.ssh/authorized_keys"
chown "$user" "$home/.ssh/authorized_keys"
chmod 600 "$home/.ssh/authorized_keys"
REMOTE
  ok "seeded - 'lab.sh deploy backup' can now reach its off-site repository"
}

cmd_deploy() {
  require_up
  cd "$REPO_ROOT"
  local books=("$@")
  [[ ${#books[@]} -gt 0 ]] || books=("${PLAYBOOKS[@]}")

  local failed=()
  for book in "${books[@]}"; do
    say "playbook: ${book}"
    # --hosts is the HOST, not its group: testlab_vm holds more than
    # one guest now, and targeting the group deployed to all of them.
    if invoke run-playbook --hosts="$HOST" \
        --playbook="playbooks/${book}.yml"; then
      ok "${book}"
    else
      bad "${book}"
      failed+=("$book")
      # The one role that can cut the connection it runs over.
      if [[ "$book" == "sshd" || "$book" == "users" || "$book" == "firewall" ]]; then
        sshq true >/dev/null 2>&1 || needs_human "The ${book} playbook failed AND the machine is no longer reachable over SSH. This role controls host keys, authorized_keys or the packet filter, so a partial run can lock the door."
      fi
    fi
    # No known_hosts fixup needed after the sshd role swaps host
    # keys: ~/.ssh/config does not record or check them for this host.
  done

  if ((${#failed[@]})); then
    say "Failed: ${failed[*]}"
    return 1
  fi
  say "All playbooks converged"
}

cmd_verify() {
  require_up
  # Everything is collected in ONE remote call: a check-per-connection
  # loop is what tripped this machine's SSH rate limiting before.
  # The heredoc is quoted so nothing expands locally; the three lists
  # arrive as positional arguments instead.
  local report status
  report="$(sshq "bash -s -- '${VERIFY_UNITS[*]}' '${VERIFY_LISTEN[*]}' '${VERIFY_LOOPBACK[*]}'" <<'REMOTE'
set -u
units="$1"; listen="$2"; loopback="$3"
for u in $units; do
  systemctl is-active --quiet "$u" && echo "ok   $u active" || echo "FAIL $u not active"
done
sockets="$(ss -Hltnu)"
for p in $listen; do
  grep -qE "[^0-9]${p}\b" <<<"$sockets" \
    && echo "ok   port $p listening" || echo "FAIL port $p not listening"
done
for p in $loopback; do
  grep -E "[^0-9]${p}\b" <<<"$sockets" | grep -qE '127\.0\.0\.1|\[::1\]' \
    && echo "ok   port $p bound to loopback" || echo "FAIL port $p not on loopback (or absent)"
done
sudo nginx -t      >/dev/null 2>&1 && echo "ok   nginx -t"      || echo "FAIL nginx -t"
sudo sshd -t       >/dev/null 2>&1 && echo "ok   sshd -t"       || echo "FAIL sshd -t"
sudo postfix check >/dev/null 2>&1 && echo "ok   postfix check" || echo "FAIL postfix check"
sudo iptables -S INPUT 2>/dev/null | head -1 | grep -q 'INPUT DROP' \
  && echo "ok   INPUT policy DROP" || echo "FAIL INPUT policy not DROP"
# 443 needs SNI: roles/http's default_server refuses a handshake for
# any name it does not serve (ssl_reject_handshake), and a handshake
# without SNI is one of those. `www` is served on every address; other
# names on the certificate (`git`, `artifacts`) answer on the tunnel
# addresses only. The chain is checked against the system trust
# store, which holds the CA seed-certs signed with. Only `Verified
# peername` proves it: s_client names a cipher for a certificate it
# rejected, and prints `Verification: OK` for a refused handshake.
sni="$(sudo sh -c 'openssl x509 -noout -ext subjectAltName \
         -in "$(ls /etc/letsencrypt/live/*/cert.pem | head -1)"' 2>/dev/null \
       | grep -oE 'DNS:www\.[^,[:space:]]+' | head -1 | cut -d: -f2)"
echo | timeout 10 openssl s_client -connect 127.0.0.1:443 \
    -servername "${sni:-none}" -verify_hostname "${sni:-none}" 2>/dev/null \
  | grep -qxF "Verified peername: ${sni}" \
  && echo "ok   verified TLS handshake on 443 as ${sni}" || echo "FAIL no verified TLS handshake on 443 as ${sni:-<no certificate>}"
# Post-quantum hybrid key exchange, offered by sshd, http, mail and imap
# wherever the host's OpenSSL/OpenSSH have it (26.04 on, not 24.04).
# The client offers nothing else, so a pass means the server really
# negotiated the hybrid rather than falling back. On 26.04 the sshd one
# is also OpenSSH's own default; it guards against KexAlgorithms ever
# dropping it, rather than proving roles/sshd added it.
pq() {
  local port="$1"; shift
  echo | timeout 10 openssl s_client -connect "127.0.0.1:${port}" "$@" \
      -groups X25519MLKEM768 2>/dev/null \
    | grep -q 'Negotiated TLS1.3 group: X25519MLKEM768'
}
if openssl list -kem-algorithms 2>/dev/null | grep -q X25519MLKEM768; then
  pq 443 -servername "${sni:-none}" && echo "ok   post-quantum key exchange on 443" || echo "FAIL no post-quantum key exchange on 443"
  pq 993                    && echo "ok   post-quantum key exchange on 993" || echo "FAIL no post-quantum key exchange on 993"
  pq 25  -starttls smtp     && echo "ok   post-quantum key exchange on 25"  || echo "FAIL no post-quantum key exchange on 25"
  pq 587 -starttls smtp     && echo "ok   post-quantum key exchange on 587" || echo "FAIL no post-quantum key exchange on 587"
  sudo sshd -T 2>/dev/null | grep -q '^kexalgorithms mlkem768x25519-sha256' \
    && echo "ok   sshd offers mlkem768x25519-sha256 first" || echo "FAIL sshd does not offer mlkem768x25519-sha256 first"
else
  echo "ok   post-quantum checks skipped: this OpenSSL has no X25519MLKEM768"
fi
# Forgejo's SSH keys (roles/sshd): looked up for git on the tunnel
# address, and on no other.
git_keys() {
  sudo sshd -T -C "user=git,host=x,addr=127.0.0.1,laddr=$1" 2>/dev/null \
    | grep -q '^authorizedkeyscommand /'
}
wg_ip4="$(ip -4 -o addr show dev wg0 2>/dev/null \
          | awk '{sub("/.*", "", $4); print $4; exit}')"
if git_keys "${wg_ip4:-none}"; then
  echo "ok   git over SSH on the tunnel address"
else
  echo "FAIL no git over SSH on the tunnel address"
fi
if git_keys 127.0.0.1; then
  echo "FAIL git over SSH outside the tunnel"
else
  echo "ok   no git over SSH outside the tunnel"
fi
REMOTE
)" && status=0 || status=$?

  if ((status != 0)); then
    # A failed call is not automatically a dead machine - it is far
    # more often a bug in the check itself. Only escalate to
    # needs_human if the host has genuinely stopped answering.
    if ping -c 1 -W 2 "$IP" >/dev/null 2>&1 && sshq true >/dev/null 2>&1; then
      bad "the verification call failed (exit ${status}) but ${HOST} is still reachable - this is a bug in verify, not a broken machine"
      return 1
    fi
    needs_human "The verification call failed and ${HOST} no longer answers SSH."
  fi

  say "Results"
  local rc=0
  while IFS= read -r line; do
    case "$line" in
      ok*)   ok "${line#ok }" ;;
      FAIL*) bad "${line#FAIL }"; rc=1 ;;
      *)     ;; # Anything else in the report is not a result.
    esac
  done <<<"$report"

  if ((rc == 0)); then
    say "verify: PASS"
  else
    say "verify: FAIL (expected until every playbook has been deployed)"
  fi
  return $rc
}

# UNVERIFIED - see SKILL.md. Stages an unattended 26.04 install but
# does not arm it; `reinstall-arm` is the separate step that reboots
# into the installer.
cmd_reinstall_stage() {
  metal_only reinstall-stage reset
  require_up
  local iso_url="${LAB_ISO_URL:?set LAB_ISO_URL to the 26.04 live-server ISO URL}"
  local key
  key="$(host_pubkey)" || { bad "no readable IdentityFile for Host ${HOST} in ~/.ssh/config"; exit 1; }

  say "Staging the installer on the machine"
  sshq "sudo mkdir -p /var/lib/autoinstall /boot/autoinstall
        sudo curl -fL --continue-at - -o /var/lib/autoinstall/ubuntu.iso '${iso_url}'
        sudo mount -o loop,ro /var/lib/autoinstall/ubuntu.iso /mnt
        sudo cp /mnt/casper/vmlinuz /mnt/casper/initrd /boot/autoinstall/
        sudo umount /mnt"

  say "Writing the autoinstall seed"
  sshq "sudo tee /var/lib/autoinstall/user-data >/dev/null <<'SEED'
#cloud-config
autoinstall:
  version: 1
  interactive-sections: []
  identity:
    hostname: ${HOST}
    username: drehtuer
    password: '!'
  ssh:
    install-server: true
    allow-pw: false
    authorized-keys:
      - ${key}
  storage:
    layout:
      name: lvm
  shutdown: reboot
SEED
        sudo touch /var/lib/autoinstall/meta-data"
  ok "staged - nothing has been armed; 'lab.sh reinstall-arm' is the step that reboots"
  info "review: ssh ${HOST} sudo cat /var/lib/autoinstall/user-data"
}

cmd_reinstall_arm() {
  [[ "${1:-}" == "--yes-i-have-console" ]] || {
    printf '\nRefusing to arm an unattended reinstall without --yes-i-have-console.\n'
    printf 'If the installer stalls or the seed is wrong, this machine can only\n'
    printf 'be recovered with a screen and keyboard attached to it.\n\n'
    exit 1
  }
  metal_only reinstall-arm reset
  require_up
  say "Arming a one-shot boot into the installer"
  sshq "sudo tee /etc/grub.d/45_autoinstall >/dev/null <<'ENTRY'
#!/bin/sh
exec tail -n +3 \\\$0
menuentry 'Ubuntu autoinstall' --id autoinstall {
  linux /autoinstall/vmlinuz autoinstall ds=nocloud\\;s=/var/lib/autoinstall/ ---
  initrd /autoinstall/initrd
}
ENTRY
        sudo chmod +x /etc/grub.d/45_autoinstall
        sudo update-grub
        sudo grub-reboot autoinstall"
  say "Rebooting into the installer"
  sshq "sudo systemctl reboot" || true
  BOOT_TIMEOUT=1800 wait_for_boot
  say "The machine answered SSH again. Confirm it is actually reinstalled:"
  # A quoted heredoc, so the remote shell is the one that expands it.
  local release
  release="$(cat <<'EOF'
. /etc/os-release; echo "  $PRETTY_NAME"; uptime -p
EOF
)"
  sshq "$release"
}

usage() {
  cat <<'USAGE'
lab.sh <command>

  check            reachability, sudo, storage, baseline, lockout guards
  snapshot [--force]
                   take the rollback baseline (archives /boot, then snapshots)
  reset            roll back to the baseline, reboot, re-arm the snapshot
  seed-certs       install a lab-CA cert so the http role skips certbot
  seed-offsite     create the SFTP account roles/backup copies to (yuggoth)
  deploy [role...] run the playbooks (all, in dependency order, by default)
  verify           check units, sockets, config validators, firewall, TLS
  reinstall-stage  UNVERIFIED: download the ISO and write the autoinstall seed
  reinstall-arm --yes-i-have-console
                   UNVERIFIED: reboot into the unattended installer

Exit 10 means the machine needs hands-on attention; stop and say so.
USAGE
}

case "${1:-}" in
  check)           shift; cmd_check "$@" ;;
  snapshot)        shift; cmd_snapshot "$@" ;;
  reset)           shift; cmd_reset "$@" ;;
  seed-certs)      shift; cmd_seed_certs "$@" ;;
  seed-offsite)    shift; cmd_seed_offsite "$@" ;;
  deploy)          shift; cmd_deploy "$@" ;;
  verify)          shift; cmd_verify "$@" ;;
  reinstall-stage) shift; cmd_reinstall_stage "$@" ;;
  reinstall-arm)   shift; cmd_reinstall_arm "$@" ;;
  *)               usage; exit 1 ;;
esac
