#!/usr/bin/env bash
#
# Add a device that cannot run new-peer.sh on itself - a Windows box,
# a phone, a router - to the tunnel.
#
#   new-peer-local.sh <inventory-host> <name> <tunnel-ipv4> <tunnel-ipv6>
#     [--lan <router-lan-address>/<prefix>
#      [--lan6 <router-ula-address>/<prefix>]]
#
# e.g.
#
#   roles/wireguard/scripts/new-peer-local.sh \
#     carcosa Cthugha 10.7.0.2 fd9c:a40e:a2a8::2
#   roles/wireguard/scripts/new-peer-local.sh \
#     carcosa M_HvP 10.7.0.5 fd9c:a40e:a2a8::5 --lan 192.168.178.1/24 \
#     --lan6 fd12:3456:789a::1/64
#
# Without --lan the peer is a device and gets a full tunnel: all of its
# traffic, both families, goes through this host.
#
# With --lan the peer is a router joining its LAN to the tunnel, the
# way a FRITZ!Box imports a WireGuard configuration ("Netzwerke
# koppeln"). Only the tunnel network is routed through it - the router
# and the machines behind it reach this host at its tunnel address and
# use their own line for everything else. The configuration is shaped
# for that import rather than for wg-quick: its Address is the router's
# own LAN address, it carries no DNS or MTU, and no comments, since
# FRITZ!OS treats the file as a LAN-LAN description and is not
# documented to accept anything beyond the plain keys. The inventory
# entry gets the LAN as `networks`, so the server accepts and routes
# it.
#
# --lan6 adds IPv6: the router's own ULA address (the FRITZ!Box shows
# it under Home Network > Network > Network Settings > IPv6 Settings),
# the tunnel's IPv6 network in AllowedIPs, and the ULA network to
# `networks`. FRITZ!OS carries IPv6 in a WireGuard tunnel from 8.0 on,
# and only in a connection set up under 8.0 or later. The ULA and not
# the global prefix, because the provider can change the global one,
# and a LAN machine only picks its ULA as the source towards the
# tunnel's ULA if it has one - on a FRITZ!Box that means "Unique Local
# Addresses: always assign". The box must also have IPv6 of its own:
# with Internet > Account Information > IPv6 set to use the native
# IPv4 connection (IPv6 through a tunnel over IPv4) it forwards the
# tunnel's IPv6 into its LAN but drops the replies; "use native IPv6
# connection" carries both ways.
#
# The one difference from new-peer.sh is where the device's private
# key is born: there on the device, here on the controller. What comes
# out is the device's whole configuration, written to
# roles/wireguard/keys/<name>.conf - which is gitignored, like
# roles/sshd/keys/ and roles/nsd/keys/ before it. Carry it to the
# device, and it stays here and nowhere else. The repository keeps
# only the public key and the preshared key, in the inventory, neither
# of which decrypts anything on its own.
#
# Prefer new-peer.sh wherever the device can run it: a key that never
# travels is a stronger position than a key that travels once.
#
# Note the consequence of not storing these: a configuration lost with
# the device cannot be reissued from here. Re-key that peer instead -
# run this again for it and replace its inventory entry.
#
# Everything else - the endpoint, the resolvers, the MTU, the server's
# public key - is read from the inventory for <inventory-host>, so a
# peer's configuration cannot drift from the tunnel it joins. The
# server's private key is read only to derive its public half, and is
# never printed.
#
# Run from the repository root: ansible.cfg is what points ansible at
# the vault password.
set -euo pipefail

usage() {
  sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 1
}

lan=""
lan6=""
if [[ "$#" -eq 4 ]]; then
  :
elif [[ "$#" -eq 6 ]] && [[ "$5" == "--lan" ]]; then
  lan="$6"
elif [[ "$#" -eq 8 ]] && [[ "$5" == "--lan" ]] && [[ "$7" == "--lan6" ]]; then
  lan="$6"
  lan6="$8"
else
  usage
fi

host="$1"
name="$2"
ip4="$3"
ip6="$4"

[[ -f ansible.cfg ]] || {
  echo "Run this from the repository root." >&2
  exit 1
}
for tool in wg ansible python3; do
  command -v "${tool}" >/dev/null || {
    echo "${tool} not found. Run this from the Dev Container." >&2
    exit 1
  }
done

# The router's own address, with the prefix of the LAN it serves. The
# network part is what the server routes to it.
if [[ -n "${lan}" ]]; then
  lan_network="$(
    python3 -c '
import ipaddress
import sys

lan = ipaddress.ip_interface(sys.argv[1])
assert lan.version == 4
assert lan.network.prefixlen < 31
assert lan.ip not in (lan.network.network_address, lan.network.broadcast_address)
print(lan.network)
' "${lan}" 2>/dev/null
  )" || {
    echo "--lan wants the router's own IPv4 LAN address with its" >&2
    echo "prefix, e.g. 192.168.178.1/24." >&2
    exit 1
  }
fi
if [[ -n "${lan6}" ]]; then
  lan6_network="$(
    python3 -c '
import ipaddress
import sys

lan = ipaddress.ip_interface(sys.argv[1])
assert lan.version == 6
assert lan.network.subnet_of(ipaddress.ip_network("fc00::/7"))
assert lan.network.prefixlen <= 64
print(lan.network)
' "${lan6}" 2>/dev/null
  )" || {
    echo "--lan6 wants the router's own IPv6 ULA address (fc00::/7) with" >&2
    echo "its prefix, e.g. fd12:3456:789a::1/64." >&2
    exit 1
  }
fi

out="roles/wireguard/keys/${name}.conf"
[[ -e "${out}" ]] && {
  echo "${out} exists. Delete it first to re-key ${name}." >&2
  exit 1
}

# Everything the peer needs from the inventory, read with
# `ansible-inventory`, which prints the variables as they are written:
# a reference like `{{ wireguard_server_private_key }}` stays a
# reference, and a vaulted value stays ciphertext. `get` below follows
# the one and decrypts the other.
#
# Not an ad-hoc `debug` of the templated values, which is what this
# used to be: since ansible-core 2.22 every value that came out of the
# vault is masked as `$REDACTED$` in Ansible's own output - and so is
# every occurrence of such a value inside another string, which turns
# the endpoint into `vpn.$REDACTED$.net` when a vaulted value happens
# to be part of the domain. That masking covers ansible-inventory's
# stdout too, but not its --output file, hence the detour through one.
# It holds nothing the repository does not already: public values and
# ciphertext.
#
# ANSIBLE_LOG_PATH matters all the same: ansible.cfg points log_path
# at log/ansible.log, and nothing that touches the vault from here
# should leave anything there.
export ANSIBLE_LOG_PATH=/dev/null
inventory="$(mktemp)"
trap 'rm -f "${inventory}"' EXIT
ansible-inventory -i inventories/machines.yml --host "${host}" \
  --output "${inventory}"
settings="$(cat "${inventory}")"

# One variable, dotted. Lists come back joined, which is the form both
# `DNS =` and `Address =` want. A vaulted value is decrypted onto
# stdout and nowhere else, so it can go straight into a pipe.
#
# `|| return` is not decoration. Every caller runs this inside a
# command substitution, where bash drops `set -e`, so without it a
# missing key or a refused template would print an empty line and
# return 0 - and the configuration would be written with
# `Endpoint = vpn.:`.
get() {
  local key_path="$1"
  local value
  value="$(
    printf '%s' "${settings}" | python3 -c '
import json
import re
import sys

top = json.load(sys.stdin)
reference = re.compile(r"\{\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*\}\}")


def resolve(value):
  # A bare "{{ name }}" is another inventory variable; anything more
  # than that would need Jinja, and is refused below.
  while isinstance(value, str) and reference.fullmatch(value):
    value = top[reference.fullmatch(value).group(1)]
  return value


value = top
for key in sys.argv[1].split("."):
  value = resolve(resolve(value)[key])
if isinstance(value, dict) and "__ansible_vault" in value:
  print(value["__ansible_vault"])
  sys.exit()
if isinstance(value, list):
  value = ", ".join(str(resolve(item)) for item in value)
if "{{" in str(value):
  sys.exit(sys.argv[1] + " is a template this script cannot resolve.")
print(value)
' "${key_path}"
  )" || return
  if [[ "${value}" == "\$ANSIBLE_VAULT"* ]]; then
    printf '%s\n' "${value}" | ansible-vault decrypt --output -
  else
    printf '%s\n' "${value}"
  fi
}

# The public half is what peers need; the private half stays in the
# pipe and is never assigned to a variable.
server_public="$(get wireguard.server.private_key | wg pubkey)"
endpoint="vpn.$(get domain)"
listen_port="$(get wireguard.listen_port)"
redirect_port="$(get wireguard.redirect_port)"
# Read here rather than inside the heredocs below, where a failed `get`
# would not stop anything, and before a key exists or a file is
# written.
network_ip4="$(get wireguard.network.ip4)"
network_ip6="$(get wireguard.network.ip6)"
dns="$(get wireguard.dns)"
mtu="$(get wireguard.mtu)"

private="$(wg genkey)"
public="$(printf '%s' "${private}" | wg pubkey)"
preshared="$(wg genpsk)"

mkdir -p "$(dirname "${out}")"
chmod 0700 "$(dirname "${out}")"
# Created before it is written to, so the private key is never
# readable by anyone else, not even for the moment between the two.
touch "${out}"
chmod 0600 "${out}"
if [[ -n "${lan}" ]]; then
  # Only the tunnel network: this host, and through it the other
  # peers. Not this host's public addresses - those are the Endpoint,
  # and routing the endpoint into its own tunnel loops.
  cat > "${out}" <<CONF
[Interface]
PrivateKey = ${private}
Address = ${lan}${lan6:+, ${lan6}}

[Peer]
PublicKey = ${server_public}
PresharedKey = ${preshared}
AllowedIPs = ${network_ip4}${lan6:+, ${network_ip6}}
Endpoint = ${endpoint}:${listen_port}
PersistentKeepalive = 25
CONF
else
  cat > "${out}" <<CONF
# ${name}, on the ${endpoint} tunnel. Generated by
# roles/wireguard/scripts/new-peer-local.sh; the matching [Peer] entry
# is in inventories/group_vars/*/wireguard.yml.
[Interface]
PrivateKey = ${private}
Address = ${ip4}/32, ${ip6}/128
# The resolver on the far end of the tunnel. With a full tunnel this
# matters: without it the device keeps using the local network's
# resolver, which then sees every name looked up.
DNS = ${dns}
MTU = ${mtu}

[Peer]
PublicKey = ${server_public}
PresharedKey = ${preshared}
# Everything, both families. The device's own LAN keeps working: its
# on-link route is more specific, on Linux through wg-quick's policy
# routing and on Windows through the interface metric.
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = ${endpoint}:${listen_port}
# On a network that permits nothing but 443 outbound, use this line
# instead - the firewall redirects it to ${listen_port} before the filter
# table sees the packet. It defeats a port filter, not a protocol one.
#Endpoint = ${endpoint}:${redirect_port}
# Hole-punching is not needed - the server has a public address - but
# a keepalive stops a mobile carrier's NAT dropping the mapping while
# the device is idle, which is what makes an incoming connection from
# another peer work.
PersistentKeepalive = 25
CONF
fi
echo "wrote ${out} - carry it to ${name}, it is not stored anywhere else" >&2

cat <<YAML

# ---------- for wireguard_peers in the inventory ----------
  - name: ${name}
    public_key: ${public}
    ip4: ${ip4}
    ip6: ${ip6}
YAML
if [[ -n "${lan}" ]]; then
  printf '    networks:\n      - %s\n' "${lan_network}"
  if [[ -n "${lan6}" ]]; then
    printf '      - %s\n' "${lan6_network}"
  fi
fi
# encrypt_string indents the block scalar to line up under its own
# key. Re-indent to the repo's 2-space style, nested one level deeper
# than the `- name:` above.
ansible-vault encrypt_string "${preshared}" --name preshared_key \
  | sed -e '1s/^/    /' -e '1!s/^ */      /'

# Not a strong guarantee - both values have already been through a
# pipe - but free.
unset private public preshared
