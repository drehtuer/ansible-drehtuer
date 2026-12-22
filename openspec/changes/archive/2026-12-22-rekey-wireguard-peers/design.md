# Design

## The FRITZ!Box configuration

FRITZ!OS (7.50 and later) imports a WireGuard file as a LAN-to-LAN link ("Netzwerke koppeln"), not as a device with a tunnel address. The only working examples of importing from a non-AVM server write the box's own LAN address as `[Interface] Address` (e.g. `192.168.178.1/24`) and list the far networks in `AllowedIPs`, and forum reports say FRITZ!OS treats LAN-LAN AllowedIPs as /24 networks. The generator follows that shape:

- `Address = <router LAN address>/<prefix>`: the box keeps its LAN as its identity; the tunnel address reserved for it in the inventory (`10.7.0.5`) is only there to satisfy the role's schema and the duplicate check.
- `AllowedIPs = 10.7.0.0/24`: the whole tunnel network, a /24 as FRITZ!OS expects. Only `carcosa` sits behind it; other peers are reachable through `carcosa`.
- Not `carcosa`'s public addresses: they are the `Endpoint`, and routing the endpoint into its own tunnel loops.
- No `DNS`, `MTU` or comments, and no IPv6: none is documented as accepted by the import, and a router resolving through a split tunnel would lose name resolution whenever the tunnel is down.

On the server, the LAN goes into the peer's `AllowedIPs` (the `networks` key), because the box sends its LAN clients with their own source addresses; without it `carcosa` drops them as spoofed.

## Reading the inventory under ansible-core 2.22

ansible-core 2.22 registers every decrypted vault value (and the values of whole-file vaults) as a secret and replaces each occurrence in its output with `$REDACTED$`, also inside other strings. `ansible-inventory`'s stdout is masked too; its `--output` file is not. That file holds only what the inventory files already hold (public values and ciphertext); the script deletes it on exit and decrypts the one value it needs, the server key, into a pipe.
