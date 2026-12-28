# TRON Wallet CLI Skill

Agent instructions for operating the TypeScript `wallet-cli` safely through its machine-readable
interface. The Skill is pinned to `@tron-walletcli/wallet-cli@5.0.0`. The core CLI covers TRON
accounts, transfers, staking, governance, contracts, signing, and chain queries. Six official
plugins add the other command groups, and a command group is unavailable until its plugin is
installed:

| Plugin | npm package | Adds |
|---|---|---|
| `sunswap` | `@sun-protocol/wallet-cli-sunswap-plugin` | SunSwap swaps and liquidity |
| `sunpump` | `@sun-protocol/wallet-cli-sunpump-plugin` | SunPump trading and launches |
| `gasfree` | `@bankofai/wallet-cli-gasfree-plugin` | Gas-free TRC-20 transfers |
| `x402` | `@bankofai/wallet-cli-x402-plugin` | x402 payments |
| `bai` | `@bankofai/wallet-cli-bai-plugin` | B.AI credits, usage, and recharge |
| `erc8004` | `@bankofai/wallet-cli-erc8004-plugin` | ERC-8004 Agent identities |

The plugin references were verified against version `1.0.0` of each plugin. A plugin runs inside
`wallet-cli` with the wallet's privileges, so install only these official packages.

## Installation

Choose either method below. Both install Skill version `3.1.0` and use
`@tron-walletcli/wallet-cli@5.0.0`.

### Method 1: Install the CLI, the plugins, then the Skill

Install the pinned npm CLI first, then the plugins you need, then the Skill through the standard
Skills CLI:

```bash
npm install --global --no-fund --no-audit @tron-walletcli/wallet-cli@5.0.0
wallet-cli plugin install @sun-protocol/wallet-cli-sunswap-plugin
wallet-cli plugin install @sun-protocol/wallet-cli-sunpump-plugin
wallet-cli plugin install @bankofai/wallet-cli-gasfree-plugin
wallet-cli plugin install @bankofai/wallet-cli-x402-plugin
wallet-cli plugin install @bankofai/wallet-cli-bai-plugin
wallet-cli plugin install @bankofai/wallet-cli-erc8004-plugin
npx skills add https://github.com/BofAI/skills/tree/main --skill wallet-cli --global --yes
```

A plugin installed by package name without a version follows the latest release, so
`wallet-cli plugin update <name>` can upgrade it later. The `npx skills` command installs only the
Skill; it does not install or update the `wallet-cli` npm package or any plugin.

### Method 2: Install everything with one script

On macOS, Linux, Git Bash, or WSL, run the repository installer:

```bash
curl -fsSL https://raw.githubusercontent.com/BofAI/skills/main/wallet-cli/install.sh | sh
```

The script installs or verifies the pinned CLI, installs the Skill, and then installs the six
plugins, all without prompting by default. A plugin that is already installed is kept as it is, and
no plugin is installed when `pluginRegistry` is not `https://registry.npmjs.org`. The
script checks each plugin with `wallet-cli plugin list -o json` and exits with an error when a plugin
install failed, a plugin is not in state `ok`, or a plugin does not come from its official package
on `https://registry.npmjs.org`. It requires a POSIX shell and standard utilities such as `mktemp`,
`cp`, `mv`, and `mkdir`.

Use `--ask` to show the complete plan and require one confirmation, `--no-plugins` to install no
plugins, `--skill-only` to leave npm packages and plugins unchanged, or `--dry-run` to preview the
operation:

```bash
curl -fsSL https://raw.githubusercontent.com/BofAI/skills/main/wallet-cli/install.sh | sh -s -- --ask
curl -fsSL https://raw.githubusercontent.com/BofAI/skills/main/wallet-cli/install.sh | sh -s -- --no-plugins
curl -fsSL https://raw.githubusercontent.com/BofAI/skills/main/wallet-cli/install.sh | sh -s -- --skill-only
curl -fsSL https://raw.githubusercontent.com/BofAI/skills/main/wallet-cli/install.sh | sh -s -- --dry-run
```

After either method, verify the installed package version and the plugins:

```bash
npm list --global --depth=0 --json @tron-walletcli/wallet-cli
wallet-cli --version
wallet-cli plugin list -o json
```

Both version checks must show `5.0.0`, and each installed plugin must show `state: "ok"`.

In 5.0.0, `--version`, `--help`, `--json-schema`, and bare `wallet-cli` skip wallet-data access.
The first operational command may upgrade persisted wallet data and return a
`command: "migration"` result without running the requested command. Inspect that result before
running the original command once more. `wallet-cli plugin list` is an operational command, so the
installer can meet this upgrade too: it lists the plugins once more after an upgrade, and it stops
with instructions when the upgrade needs the master password.

## Contents

- [SKILL.md](SKILL.md) — operational rules and version boundary
- [install.sh](install.sh) — one-command Skill, pinned CLI, and plugin setup
- [references/commands.md](references/commands.md) — command-family routing and plugin management
- [references/machine-interface.md](references/machine-interface.md) — JSON, exit-code, and transaction-state contract
- [references/safety.md](references/safety.md) — authorization, confirmation, secret, plugin, and retry rules
- [references/plugins/](references/plugins/) — one reference per plugin, read only when that plugin's
  commands are used: [sunswap](references/plugins/sunswap.md), [sunpump](references/plugins/sunpump.md),
  [gasfree](references/plugins/gasfree.md), [x402](references/plugins/x402.md),
  [bai](references/plugins/bai.md), [erc8004](references/plugins/erc8004.md)

## Requirements

- Node.js `>=24.22.1 <25 || >=26.12.1` when installing or running the npm CLI and its plugins
- Git, a POSIX shell, and standard POSIX utilities for the one-command installer
- Explicit network selection for chain operations

The Skill never authorizes an installer or Agent to collect wallet passwords, mnemonics, or private
keys.
