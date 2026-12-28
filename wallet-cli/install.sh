#!/bin/sh
set -eu

SKILL_NAME="wallet-cli"
CLI_PACKAGE="@tron-walletcli/wallet-cli"
CLI_VERSION="5.0.0"
# One "<plugin name>=<npm package>" per line. Each is installed without a version,
# so wallet-cli records it as <package>@latest and `wallet-cli plugin update` can upgrade it.
PLUGINS="sunswap=@sun-protocol/wallet-cli-sunswap-plugin
sunpump=@sun-protocol/wallet-cli-sunpump-plugin
gasfree=@bankofai/wallet-cli-gasfree-plugin
x402=@bankofai/wallet-cli-x402-plugin
bai=@bankofai/wallet-cli-bai-plugin
erc8004=@bankofai/wallet-cli-erc8004-plugin"
PLUGIN_REGISTRY="https://registry.npmjs.org"

TAG="${WALLET_CLI_SKILL_TAG:-main}"
REPO="${WALLET_CLI_SKILL_REPO:-https://github.com/BofAI/skills.git}"
CLIENT="${WALLET_CLI_SKILL_CLIENT:-auto}"
SKILLS_DIR_OVERRIDE="${WALLET_CLI_SKILLS_DIR:-}"
SKIP_CLI_INSTALL="${WALLET_CLI_SKIP_CLI_INSTALL:-0}"
ASSUME_YES="${WALLET_CLI_INSTALL_YES:-1}"
SKIP_PLUGINS=0
DRY_RUN=0
WORKDIR=""
SOURCE_DIR=""
CLI_ACTION="skip"
CURRENT_CLI_VERSION=""
PLUGIN_ACTION="install"
PLUGIN_STATES=""
PLUGIN_PROBLEMS=""
INSTALL_FAILURES=""

info() {
  printf '==> %s\n' "$1"
}

fail() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

require_posix_tools() {
  missing=""
  for tool in mktemp mkdir cp mv rm date dirname; do
    if ! command_exists "$tool"; then
      missing="${missing}${missing:+, }${tool}"
    fi
  done
  if [ "$CLIENT" = "auto" ]; then
    for tool in env grep; do
      if ! command_exists "$tool"; then
        missing="${missing}${missing:+, }${tool}"
      fi
    done
  fi
  [ -z "$missing" ] || fail "Required POSIX tools are missing from PATH: ${missing}. On Windows, use the standard 'npx skills add' installation or run this script from Git Bash/WSL with a complete POSIX PATH."
}

truthy() {
  case "${1:-}" in
    1|true|yes) return 0 ;;
    *) return 1 ;;
  esac
}

usage() {
  cat <<EOF
Usage: install.sh [--client auto|codex|claude|all] [--skills-dir <dir>] [--tag <ref>] [--yes|--ask] [--skill-only] [--no-plugins] [--dry-run]

Install the ${SKILL_NAME} Skill, ${CLI_PACKAGE}@${CLI_VERSION}, and the six
official wallet-cli plugins (sunswap, sunpump, gasfree, x402, bai, erc8004).
Installation is non-interactive by default; use --ask to require one
confirmation for the complete plan, --no-plugins to install no plugins, or
--skill-only to leave global npm packages and wallet-cli plugins unchanged.

Plugins run inside wallet-cli with the wallet's privileges. A plugin that is
already installed is kept as it is.

Options:
  --client            Target client. Default: auto.
  --skills-dir        Override the target Skills directory.
  --tag               Git branch or tag to install. Default: ${TAG}.
  --yes               Install without prompting. This is the default.
  --ask               Show the complete plan and ask once before installation.
  --skill-only        Install only the Skill; do not install or change the npm CLI
                      or any wallet-cli plugin.
  --skip-cli-install  Alias for --skill-only.
  --no-plugins        Do not install wallet-cli plugins.
  --dry-run           Preview actions without changing files or packages.
  -h, --help          Show this help.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --client)
      [ "$#" -ge 2 ] || fail "--client requires a value"
      CLIENT="$2"
      shift 2
      ;;
    --client=*)
      CLIENT="${1#--client=}"
      shift
      ;;
    --skills-dir)
      [ "$#" -ge 2 ] || fail "--skills-dir requires a value"
      SKILLS_DIR_OVERRIDE="$2"
      shift 2
      ;;
    --skills-dir=*)
      SKILLS_DIR_OVERRIDE="${1#--skills-dir=}"
      shift
      ;;
    --tag)
      [ "$#" -ge 2 ] || fail "--tag requires a value"
      TAG="$2"
      shift 2
      ;;
    --tag=*)
      TAG="${1#--tag=}"
      shift
      ;;
    --yes)
      ASSUME_YES=1
      shift
      ;;
    --ask)
      ASSUME_YES=0
      shift
      ;;
    --skill-only|--skip-cli-install)
      SKIP_CLI_INSTALL=1
      shift
      ;;
    --no-plugins)
      SKIP_PLUGINS=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "Unknown argument: $1"
      ;;
  esac
done

case "$CLIENT" in
  auto|codex|claude|all) ;;
  *) fail "--client must be auto, codex, claude, or all" ;;
esac

command_exists git || fail "git is required to install ${SKILL_NAME}."
if [ "$DRY_RUN" != "1" ]; then
  require_posix_tools
fi

check_node_and_npm() {
  node_range='>=24.22.1 <25 || >=26.12.1'
  command_exists node || fail "Node.js ${node_range} is required to install ${CLI_PACKAGE}."
  node -e '
    const version = process.versions.node;
    const [major, minor, patch] = version.split(".").map(Number);
    const minimum = major === 24 ? [22, 1] : major === 26 ? [12, 1] : null;
    const supported = /^\d+\.\d+\.\d+$/.test(version) && (
      major > 26 || (minimum && (minor > minimum[0] || (minor === minimum[0] && patch >= minimum[1])))
    );
    process.exit(supported ? 0 : 1);
  ' 2>/dev/null || fail "Node.js ${node_range} is required; detected $(node --version 2>/dev/null || printf 'unknown')."
  command_exists npm || fail "npm is required to install ${CLI_PACKAGE}."
}

installed_cli_version() {
  if ! command_exists wallet-cli || ! command_exists npm || ! command_exists node; then
    return 1
  fi
  npm list --global --depth=0 --json "$CLI_PACKAGE" 2>/dev/null |
    node -e '
      let input = "";
      process.stdin.setEncoding("utf8");
      process.stdin.on("data", chunk => input += chunk);
      process.stdin.on("end", () => {
        const data = JSON.parse(input);
        const version = data.dependencies?.[process.argv[1]]?.version;
        if (!version) process.exit(1);
        process.stdout.write(version);
      });
    ' "$CLI_PACKAGE" 2>/dev/null
}

# npm list reads npm's global prefix, but the wallet-cli that runs is the first one on PATH.
require_path_cli_version() {
  if path_version="$(wallet-cli --version 2>/dev/null </dev/null)" && [ "$path_version" = "$CLI_VERSION" ]; then
    return
  fi
  fail "npm has ${CLI_PACKAGE}@${CLI_VERSION} installed globally, but 'wallet-cli --version' on PATH ($(command -v wallet-cli || printf 'not found')) did not succeed with version ${CLI_VERSION} (it printed '${path_version:-nothing}'). Put npm's global bin directory first on PATH, then run this installer again."
}

prepare_cli_install() {
  if truthy "$SKIP_CLI_INSTALL"; then
    CLI_ACTION="skip"
    return
  fi

  if [ "$DRY_RUN" != "1" ]; then
    check_node_and_npm
  fi

  CURRENT_CLI_VERSION="$(installed_cli_version || true)"
  if [ "$CURRENT_CLI_VERSION" = "$CLI_VERSION" ]; then
    require_path_cli_version
    CLI_ACTION="keep"
    return
  fi

  CLI_ACTION="install"
}

prepare_plugin_install() {
  if truthy "$SKIP_CLI_INSTALL" || [ "$SKIP_PLUGINS" = "1" ]; then
    PLUGIN_ACTION="skip"
  fi
}

show_plugin_plan() {
  if [ "$PLUGIN_ACTION" = "skip" ]; then
    if truthy "$SKIP_CLI_INSTALL"; then
      printf '  Plugins: unchanged (--skill-only)\n'
    else
      printf '  Plugins: unchanged (--no-plugins)\n'
    fi
    return
  fi

  printf '  Plugins: install each one that is missing (wallet-cli plugin install, latest version),\n'
  printf '  keep each one that is installed, then verify all six with wallet-cli plugin list:\n'
  for entry in $PLUGINS; do
    printf '    %-8s %s\n' "${entry%%=*}" "${entry#*=}"
  done
}

show_plan() {
  printf '\nInstallation plan:\n'
  printf '  Skill source: %s @ %s\n' "$REPO" "$TAG"
  if [ -n "$SKILLS_DIR_OVERRIDE" ]; then
    printf '  Skill target: %s/%s\n' "$SKILLS_DIR_OVERRIDE" "$SKILL_NAME"
  elif [ "$targets" = "all" ]; then
    printf '  Skill targets: %s/%s and %s/%s\n' \
      "$(default_skills_dir codex)" "$SKILL_NAME" \
      "$(default_skills_dir claude)" "$SKILL_NAME"
  else
    printf '  Skill target: %s/%s\n' "$(default_skills_dir "$targets")" "$SKILL_NAME"
  fi

  case "$CLI_ACTION" in
    skip)
      printf '  npm CLI: unchanged (--skill-only)\n'
      ;;
    keep)
      printf '  npm CLI: %s@%s already installed\n' "$CLI_PACKAGE" "$CLI_VERSION"
      ;;
    install)
      if [ -n "$CURRENT_CLI_VERSION" ]; then
        printf '  npm CLI: replace wallet-cli %s with %s@%s globally\n' \
          "$CURRENT_CLI_VERSION" "$CLI_PACKAGE" "$CLI_VERSION"
      else
        printf '  npm CLI: install %s@%s globally\n' "$CLI_PACKAGE" "$CLI_VERSION"
      fi
      ;;
  esac

  show_plugin_plan

  if truthy "$ASSUME_YES"; then
    printf '  Confirmation: skipped (--yes is the default)\n'
  else
    printf '  Confirmation: required (--ask)\n'
  fi
}

confirm_plan() {
  if truthy "$ASSUME_YES"; then
    return
  fi

  if ! { exec 3<>/dev/tty; } 2>/dev/null; then
    fail "--ask requires an interactive terminal; rerun with --yes or --dry-run."
  fi

  printf '\nProceed with this installation? [y/N] ' >&3
  answer=""
  IFS= read -r answer <&3 || fail "Unable to read confirmation from the terminal."
  exec 3>&-
  case "$answer" in
    y|Y|yes|YES|Yes) ;;
    *) fail "Installation canceled." ;;
  esac
}

install_cli() {
  case "$CLI_ACTION" in
    skip)
      info "Left global npm packages unchanged."
      return
      ;;
    keep)
      info "${CLI_PACKAGE}@${CLI_VERSION} is already available."
      return
      ;;
  esac

  npm install --global --no-fund --no-audit "${CLI_PACKAGE}@${CLI_VERSION}"
  installed_version="$(installed_cli_version || true)"
  [ "$installed_version" = "$CLI_VERSION" ] || fail "Expected wallet-cli ${CLI_VERSION}, found ${installed_version:-unknown}."
  require_path_cli_version
  info "Installed ${CLI_PACKAGE}@${installed_version}."
}

# Prints one "<name> <state> <version> <source.spec> <source.registry>" line per installed
# plugin. When wallet-cli does not answer with a plugin list, it prints the reason instead and
# fails.
plugin_states() {
  wallet-cli plugin list -o json 2>/dev/null </dev/null |
    node -e '
      let input = "";
      process.stdin.setEncoding("utf8");
      process.stdin.on("data", chunk => input += chunk);
      process.stdin.on("end", () => {
        let result;
        try { result = JSON.parse(input); } catch { result = {}; }
        if (result.command === "plugin.list" && result.success === true) {
          for (const plugin of result.data) {
            const { spec = "unknown", registry = "unknown" } = plugin.source || {};
            console.log(`${plugin.name} ${plugin.state} ${plugin.version || "unknown"} ${spec} ${registry}`);
          }
          return;
        }
        if (result.command === "migration") {
          process.stdout.write(result.data?.upgraded === true ? "migration" : "migration not completed");
        } else {
          process.stdout.write(result.error?.code || "no result");
        }
        process.exit(1);
      });
    '
}

# Sets PLUGIN_STATES. wallet-cli does not run the requested command in the invocation
# that upgrades its local wallet data, so one upgrade result is followed by one more try.
read_plugin_states() {
  if PLUGIN_STATES="$(plugin_states)"; then
    return 0
  fi
  if [ "$PLUGIN_STATES" = "migration" ]; then
    info "wallet-cli upgraded its local wallet data instead of running the command; listing plugins again."
    if PLUGIN_STATES="$(plugin_states)"; then
      return 0
    fi
  fi
  add_problem "wallet-cli plugin list did not return a plugin list (${PLUGIN_STATES})."
  if [ "$PLUGIN_STATES" = "migration_required" ]; then
    add_problem "wallet-cli must upgrade its local wallet data first. Run 'wallet-cli plugin list' in a terminal, then run this installer again."
  fi
  return 1
}

add_problem() {
  PLUGIN_PROBLEMS="${PLUGIN_PROBLEMS}${PLUGIN_PROBLEMS:+
}  $1"
}

# $1: plugin name, $2: field to print (state, version, spec, or registry)
plugin_field() {
  printf '%s\n' "$PLUGIN_STATES" | while read -r listed_name listed_state listed_version listed_spec listed_registry; do
    if [ "$listed_name" = "$1" ]; then
      case "$2" in
        state) printf '%s' "$listed_state" ;;
        version) printf '%s' "$listed_version" ;;
        spec) printf '%s' "$listed_spec" ;;
        registry) printf '%s' "$listed_registry" ;;
      esac
    fi
  done
}

# Prints the effective pluginRegistry, the registry `plugin install` downloads from. Prints
# nothing when wallet-cli does not answer with it.
plugin_registry() {
  wallet-cli config pluginRegistry -o json 2>/dev/null </dev/null |
    node -e '
      let input = "";
      process.stdin.setEncoding("utf8");
      process.stdin.on("data", chunk => input += chunk);
      process.stdin.on("end", () => {
        let result;
        try { result = JSON.parse(input); } catch { result = {}; }
        if (result.command === "config" && result.success === true && typeof result.data?.value === "string") {
          process.stdout.write(result.data.value);
        }
      });
    '
}

# Reads a failed `plugin install -o json` result on stdin and prints its error.code.
install_error_code() {
  node -e '
    let input = "";
    process.stdin.setEncoding("utf8");
    process.stdin.on("data", chunk => input += chunk);
    process.stdin.on("end", () => {
      let result;
      try { result = JSON.parse(input); } catch { result = {}; }
      process.stdout.write(result.error?.code || "unknown");
    });
  '
}

install_plugins() {
  if [ "$PLUGIN_ACTION" = "skip" ]; then
    info "Left wallet-cli plugins unchanged."
    return
  fi

  read_plugin_states || return 0

  install_allowed=""
  for entry in $PLUGINS; do
    name="${entry%%=*}"
    package="${entry#*=}"
    if [ -n "$(plugin_field "$name" state)" ]; then
      info "Plugin ${name} is already installed; kept as it is."
      continue
    fi
    if [ -z "$install_allowed" ]; then
      registry="$(plugin_registry || true)"
      if [ "$registry" = "$PLUGIN_REGISTRY" ]; then
        install_allowed="yes"
      else
        install_allowed="no"
        add_problem "pluginRegistry is ${registry:-not readable}, not ${PLUGIN_REGISTRY}, so no plugin was installed. Install the plugins yourself if you trust that registry, or restore the default with 'wallet-cli config pluginRegistry --unset' and run this installer again."
      fi
    fi
    [ "$install_allowed" = "yes" ] || continue
    info "Installing plugin ${name} from ${package}"
    # A failure is not fatal yet: every plugin is verified below with plugin list.
    install_status=0
    install_result="$(wallet-cli plugin install "$package" -o json 2>/dev/null </dev/null)" || install_status=$?
    if [ "$install_status" != "0" ]; then
      install_code="$(printf '%s' "$install_result" | install_error_code)"
      INSTALL_FAILURES="${INSTALL_FAILURES} ${name}=${install_code} "
      add_problem "${name}: wallet-cli plugin install failed (exit ${install_status}, ${install_code})."
    fi
  done

  read_plugin_states || return 0

  for entry in $PLUGINS; do
    name="${entry%%=*}"
    package="${entry#*=}"
    state="$(plugin_field "$name" state)"
    case "$state" in
      ok)
        spec="$(plugin_field "$name" spec)"
        registry="$(plugin_field "$name" registry)"
        case "$spec" in
          "$package@latest"|"$package"@[0-9]*) official_spec=1 ;;
          *) official_spec=0 ;;
        esac
        if [ "$official_spec" = "1" ] && [ "${registry%/}" = "$PLUGIN_REGISTRY" ]; then
          info "Verified plugin ${name} $(plugin_field "$name" version) (state ok, source ${spec})."
        else
          add_problem "${name}: installed from ${spec} at ${registry}; expected ${package}@latest or an exact version at ${PLUGIN_REGISTRY}. It was left as it is; check where it came from before you use it."
        fi
        ;;
      "")
        case "$INSTALL_FAILURES" in
          *" ${name}=plugin_integrity "*)
            add_problem "${name}: not installed. The download did not match the registry's integrity value; do not retry until you have checked the registry and the network path."
            ;;
          *)
            if [ "$install_allowed" = "no" ]; then
              add_problem "${name}: not installed."
            else
              add_problem "${name}: not installed. Run: wallet-cli plugin install ${package}"
            fi
            ;;
        esac
        ;;
      *)
        add_problem "${name}: state ${state}. Run: wallet-cli plugin list"
        ;;
    esac
  done
}

cleanup() {
  if [ -n "$WORKDIR" ] && [ -d "$WORKDIR" ]; then
    rm -rf "$WORKDIR"
  fi
}

interrupted() {
  trap - 0 HUP INT TERM
  cleanup
  exit 1
}

trap cleanup 0
trap interrupted HUP INT TERM

detect_client() {
  if env | grep -q '^CODEX_'; then
    printf 'codex'
    return
  fi
  if env | grep -q '^CLAUDE'; then
    printf 'claude'
    return
  fi
  if [ -d "$HOME/.codex/skills/${SKILL_NAME}" ] && [ ! -d "$HOME/.claude/skills/${SKILL_NAME}" ]; then
    printf 'codex'
    return
  fi
  if [ -d "$HOME/.claude/skills/${SKILL_NAME}" ] && [ ! -d "$HOME/.codex/skills/${SKILL_NAME}" ]; then
    printf 'claude'
    return
  fi
  printf 'all'
}

default_skills_dir() {
  case "$1" in
    codex) printf '%s/.codex/skills' "$HOME" ;;
    claude) printf '%s/.claude/skills' "$HOME" ;;
    *) fail "Unknown client: $1" ;;
  esac
}

next_backup_path() {
  skills_dir="$1"
  stamp="$(date +%Y%m%d-%H%M%S)"
  backup="$skills_dir/.backups/${SKILL_NAME}-$stamp"
  suffix=1
  while [ -e "$backup" ] || [ -L "$backup" ]; do
    suffix=$((suffix + 1))
    backup="$skills_dir/.backups/${SKILL_NAME}-$stamp-$suffix"
  done
  printf '%s' "$backup"
}

install_skill() {
  skills_dir="$1"
  target="$skills_dir/${SKILL_NAME}"

  if [ "$DRY_RUN" = "1" ]; then
    info "Would install ${SKILL_NAME} to $target"
    if [ -e "$target" ] || [ -L "$target" ]; then
      info "Would preserve the existing install under $skills_dir/.backups/"
    fi
    return
  fi

  mkdir -p "$skills_dir"
  if [ -e "$target" ] || [ -L "$target" ]; then
    backup="$(next_backup_path "$skills_dir")"
    mkdir -p "$(dirname "$backup")"
    mv "$target" "$backup"
    info "Moved the existing Skill to $backup"
  fi

  cp -R "$SOURCE_DIR" "$target"
  info "Installed Skill at $target"
}

if [ "$DRY_RUN" = "1" ]; then
  SOURCE_DIR="<temporary-clone>/${SKILL_NAME}"
else
  WORKDIR="$(mktemp -d 2>/dev/null || mktemp -d -t "${SKILL_NAME}-install")"
  clone_dir="$WORKDIR/skills"
  info "Cloning ${REPO} at ${TAG}"
  git clone --depth 1 --branch "$TAG" "$REPO" "$clone_dir"
  SOURCE_DIR="$clone_dir/${SKILL_NAME}"
  [ -f "$SOURCE_DIR/SKILL.md" ] || fail "${SKILL_NAME}/SKILL.md was not found in the cloned repository."
fi

targets="$CLIENT"
if [ "$CLIENT" = "auto" ]; then
  targets="$(detect_client)"
fi

prepare_cli_install
prepare_plugin_install
show_plan

if [ "$DRY_RUN" = "1" ]; then
  printf '\nDry run complete; no Skill files, npm packages, or plugins were changed.\n'
  exit 0
fi

confirm_plan
install_cli

if [ -n "$SKILLS_DIR_OVERRIDE" ]; then
  install_skill "$SKILLS_DIR_OVERRIDE"
elif [ "$targets" = "all" ]; then
  install_skill "$(default_skills_dir codex)"
  install_skill "$(default_skills_dir claude)"
else
  install_skill "$(default_skills_dir "$targets")"
fi

install_plugins

printf '\n%s installed.\n' "$SKILL_NAME"
if [ "$CLI_ACTION" = "skip" ]; then
  printf 'The npm CLI and its plugins were left unchanged; install %s@%s and the plugins you need before using the Skill.\n' \
    "$CLI_PACKAGE" "$CLI_VERSION"
else
  printf 'Verified CLI: wallet-cli %s\n' "$(installed_cli_version)"
fi
if [ -n "$PLUGIN_PROBLEMS" ]; then
  printf 'Error: not every wallet-cli plugin is ready:\n%s\n' "$PLUGIN_PROBLEMS" >&2
  exit 1
fi
