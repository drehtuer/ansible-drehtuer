"""
Check, and on request fix, that KeePass holds every vault secret.

openspec/specs/secrets/spec.md keeps every vault-encrypted value and
file of the repository also in a KeePass database outside it:
production ones in carcosa.kdbx, testlab ones in testlab.kdbx, laid
out after the repository's paths:

  inline `!vault` value     -> entry <key.path> in group <file>
  whole vault-encrypted file -> entry <name> in group <directory>,
                                with the content as attachment <name>
  the vault password         -> entry ansible-vault in group encryption

A list item is named by its `name` (`wireguard_peers[Cthugha]`), or
by its index where it has none or the name is a template
(`nsd.zones[0]`, named `{{ domain }}`).

The default is a dry run: it lists what would be added or changed and
the entries only KeePass has, and writes nothing. `--apply` writes.
Nothing ever prints a secret, only entry paths.

It writes through keepassxc-cli (the Dev Container has it, see
.devcontainer/Dockerfile): a file pykeepass had saved was refused by
KeePass 2 on Windows. Close KeePass on every device before `--apply`,
so none of them overwrites the change with its own copy.

Run it in the Dev Container, where ~/keepass is the KeePass folder:

  invoke keepass-sync [--apply] [--database carcosa]
  python3 tests/keepass_sync.py [--apply] [--dir DIR] [carcosa|testlab ...]
"""

import argparse
import getpass
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml
from ansible.parsing.vault import VaultLib, VaultSecret

ROOT = Path(__file__).resolve().parents[1]
DATABASES = ("carcosa", "testlab")
TESTLAB_HOSTS = {"yuggoth", "hastur", "nyarlathotep"}
# Kept in KeePass only, never in git (see .gitignore), so their
# entries have nothing in the repository to match.
KEEPASS_ONLY = ("roles/wireguard/keys/", "Recycle Bin/")


class Vaulted:
    """A `!vault` value, still encrypted."""

    def __init__(self, text: str) -> None:
        """Keep the ciphertext."""
        self.text = text


class Loader(yaml.SafeLoader):
    """SafeLoader that reads `!vault` into Vaulted."""


Loader.add_constructor("!vault", lambda loader, node: Vaulted(loader.construct_scalar(node)))


def walk(node, path: str):
    """Yield (key path, Vaulted) for every vaulted value below node."""
    if isinstance(node, Vaulted):
        yield path, node
    elif isinstance(node, dict):
        for key, value in node.items():
            yield from walk(value, f"{path}.{key}" if path else str(key))
    elif isinstance(node, list):
        for index, value in enumerate(node):
            name = value.get("name") if isinstance(value, dict) else None
            label = name if isinstance(name, str) and "{{" not in name else index
            yield from walk(value, f"{path}[{label}]")


def database_for(path: str) -> str:
    """Name the database a secret from this repository path belongs in."""
    parts = path.split("/")
    if path.startswith("inventories/group_vars/testlab/"):
        return "testlab"
    if parts[:2] == ["inventories", "host_vars"] and parts[2] in TESTLAB_HOSTS:
        return "testlab"
    name = parts[-1]
    if name.startswith("ssh_") and name.split("_")[1] in TESTLAB_HOSTS:
        return "testlab"
    return "carcosa"


def read_vaulted() -> tuple[dict[str, list[tuple[str, str, bool]]], dict]:
    """
    Decrypt every vault secret of the repository.

    Returns the layout and the values apart, so what is printed - the
    layout, entry paths only - never comes from where a value is kept:
    layout is {database: [(group, title, is_attachment)]}, values is
    {(group, title): bytes}.
    """
    vault_password = (ROOT / "vault/secret.txt").read_bytes().strip()
    vault = VaultLib([("default", VaultSecret(vault_password))])
    tracked = subprocess.run(
        ["git", "ls-files"],  # noqa: S607 - git from PATH, like every tool here
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    ).stdout.split()
    layout: dict[str, list[tuple[str, str, bool]]] = {db: [] for db in DATABASES}
    values: dict[tuple[str, str], bytes] = {}
    for file in sorted(tracked):
        content = (ROOT / file).read_bytes()
        whole = content.startswith(b"$ANSIBLE_VAULT")
        if whole or file.endswith(".aes256"):
            directory, name = file.rsplit("/", 1)
            name = name.removesuffix(".aes256")
            layout[database_for(file)].append((directory, name, True))
            values[(directory, name)] = vault.decrypt(content)
        elif file.startswith("inventories/") and file.endswith(".yml"):
            if b"!vault" not in content:
                continue
            for doc in yaml.load_all(content, Loader=Loader):
                for key, value in walk(doc, ""):
                    layout[database_for(file)].append((file, key, False))
                    values[(file, key)] = vault.decrypt(value.text.encode())
    layout["carcosa"].append(("encryption", "ansible-vault", False))
    values[("encryption", "ansible-vault")] = vault_password
    return layout, values


class KeePass:
    """One database, driven through keepassxc-cli."""

    def __init__(self, path: Path, master: str) -> None:
        """Open nothing yet: every call unlocks the file anew."""
        self.path = str(path)
        self.master = master

    def run(self, *args: str, extra: str | None = None) -> bytes:
        """Run one keepassxc-cli command and return its output."""
        # keepassxc-cli reads the master password, then any password the
        # command asks for, one line each from stdin.
        stdin = self.master + "\n" + (extra + "\n" if extra is not None else "")
        # No shell; the arguments are this script's own.
        proc = subprocess.run(  # noqa: S603 - no shell, see above
            ["keepassxc-cli", *args],  # noqa: S607 - from PATH, in the image
            input=stdin.encode(),
            capture_output=True,
        )
        if proc.returncode != 0:
            error = proc.stderr.decode(errors="replace")
            prompt = f"Enter password to unlock {self.path}:"
            error = error.replace(prompt, "").strip()
            raise SystemExit(f"keepassxc-cli {args[0]} failed: {error}")
        return proc.stdout

    def listing(self) -> tuple[set[str], set[str]]:
        """Return the paths of all groups and of all entries."""
        lines = self.run("ls", "-R", "-f", self.path).decode().splitlines()
        # An empty group is listed as `<group>/[empty]`.
        lines = [line for line in lines if not line.endswith("[empty]")]
        groups = {line.rstrip("/") for line in lines if line.endswith("/")}
        entries = {line for line in lines if not line.endswith("/")}
        return groups, entries

    def password(self, entry: str) -> str:
        """Return an entry's password."""
        out = self.run("show", "-s", "-a", "password", self.path, entry)
        return out.decode().removesuffix("\n")

    def attachment(self, entry: str, name: str) -> bytes | None:
        """Return an attachment's content, or None if there is none."""
        try:
            return self.run("attachment-export", "--stdout", self.path, entry, name)
        except SystemExit:
            return None


def store_password(kp: KeePass, path: str, exists: bool, value: str) -> None:
    """Add or update an entry's password."""
    kp.run("edit" if exists else "add", "-p", kp.path, path, extra=value)


def store_attachment(kp: KeePass, path: str, exists: bool, data: bytes) -> None:
    """Attach a file to its entry, which is named like it."""
    if not exists:
        kp.run("add", kp.path, path)
    # The plaintext touches only memory-backed /dev/shm, and only for as
    # long as keepassxc-cli takes to read it.
    fd, tmp = tempfile.mkstemp(dir="/dev/shm")  # noqa: S108 - see above
    try:
        os.write(fd, data)
        os.close(fd)
        kp.run("attachment-import", "-f", kp.path, path, path.rsplit("/", 1)[1], tmp)
    finally:
        os.unlink(tmp)


def ensure_group(kp: KeePass, groups: set[str], group: str) -> None:
    """Create a group and its parents where they are missing."""
    parts = group.split("/")
    for i in range(1, len(parts) + 1):
        prefix = "/".join(parts[:i])
        if prefix not in groups:
            kp.run("mkdir", kp.path, prefix)
            groups.add(prefix)


def same(kp: KeePass, path: str, value: bytes, is_attachment: bool) -> bool:
    """Tell whether an existing entry already holds the value."""
    if is_attachment:
        return kp.attachment(path, path.rsplit("/", 1)[1]) == value
    return kp.password(path) == value.decode()


def sync(
    kp: KeePass,
    layout: list[tuple[str, str, bool]],
    values: dict[tuple[str, str], bytes],
    apply: bool,
) -> int:
    """Report, and with apply write, what differs; return the count."""
    groups, entries = kp.listing()
    changes = 0
    for group, title, is_attachment in sorted(layout):
        path = f"{group}/{title}"
        exists = path in entries
        value = values[(group, title)]
        if not is_attachment and b"\n" in value:
            print(f"  skipped  {path}: a multi-line value cannot be a password")
            continue
        if exists and same(kp, path, value, is_attachment):
            continue
        note = f" (attachment {title})" if is_attachment else ""
        print(f"  {'update' if exists else 'add   '}   {path}{note}")
        if apply:
            ensure_group(kp, groups, group)
            if is_attachment:
                store_attachment(kp, path, exists, value)
            else:
                store_password(kp, path, exists, value.decode())
        changes += 1

    wanted_paths = {f"{group}/{title}" for group, title, _ in layout}
    for path in sorted(entries - wanted_paths):
        if not path.startswith(KEEPASS_ONLY):
            print(f"  only in KeePass, left alone: {path}")
    if not changes:
        print("  up to date")
    else:
        print(f"  {changes} change(s) {'written' if apply else 'not written (dry run)'}")
    return changes


def main() -> int:
    """Check, or with --apply fix, each database in turn."""
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--apply", action="store_true", help="write the changes")
    parser.add_argument(
        "--dir",
        type=Path,
        default=Path.home() / "keepass",
        help="folder holding the databases (default: ~/keepass)",
    )
    parser.add_argument(
        "databases",
        nargs="*",
        metavar="database",
        help="carcosa, testlab (default: both)",
    )
    args = parser.parse_args()
    unknown = set(args.databases) - set(DATABASES)
    if unknown:
        parser.error(f"unknown database: {', '.join(sorted(unknown))}")
    if not shutil.which("keepassxc-cli"):
        raise SystemExit("keepassxc-cli not found: run this in the Dev Container")
    layout, values = read_vaulted()
    pending = 0
    for name in args.databases or DATABASES:
        path = args.dir / f"{name}.kdbx"
        if not path.is_file():
            raise SystemExit(
                f"{path} not found - is KEEPASS_ANSIBLE_DIR set on the host?"
                " See doc/environment-setup.adoc."
            )
        print(f"{name}.kdbx: {len(layout[name])} secret(s) in the repository")
        kp = KeePass(path, getpass.getpass(f"Master password for {name}.kdbx: "))
        changes = sync(kp, layout[name], values, args.apply)
        pending += 0 if args.apply else changes
    return 1 if pending else 0


if __name__ == "__main__":
    sys.exit(main())
