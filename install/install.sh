#!/usr/bin/env bash
# Bootstraps this dotfiles repo onto a fresh Mac/Linux/WSL machine.
# No brew: everything is installed via curl (prebuilt binaries / official
# install scripts) or git clone. Safe to re-run — every step is idempotent.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCAL_BIN="$HOME/.local/bin"
MANUAL_STEPS=()

log()  { printf '==> %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }

have() { command -v "$1" >/dev/null 2>&1; }

os() {
  case "$(uname -s)" in
    Darwin) echo "mac" ;;
    Linux)
      if grep -qi microsoft /proc/version 2>/dev/null; then
        echo "wsl"
      else
        echo "linux"
      fi
      ;;
    *) echo "unknown" ;;
  esac
}

arch() {
  case "$(uname -m)" in
    arm64|aarch64) echo "arm64" ;;
    x86_64|amd64)  echo "x86_64" ;;
    *) uname -m ;;
  esac
}

OS="$(os)"
ARCH="$(arch)"

# Symlink $1 (repo path) -> $2 (target path), backing up any existing
# non-symlink target first. No-op if already linked correctly.
link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    return 0
  fi
  if [[ -e "$dst" || -L "$dst" ]]; then
    local backup="${dst}.bak.$(date +%Y%m%d%H%M%S)"
    log "backing up existing $dst -> $backup"
    mv "$dst" "$backup"
  fi
  ln -s "$src" "$dst"
  log "linked $dst -> $src"
}

# Downloads the GitHub release asset whose name matches $2 (grep -E pattern)
# from repo $1, and writes it to $3.
download_release_asset() {
  local repo="$1" pattern="$2" dest="$3"
  local url
  url=$(curl -fsSL "https://api.github.com/repos/${repo}/releases/latest" \
    | grep -oE '"browser_download_url": *"[^"]+"' \
    | cut -d'"' -f4 \
    | grep -E "$pattern" \
    | head -n1)
  if [[ -z "$url" ]]; then
    warn "could not find a release asset matching '$pattern' for $repo"
    return 1
  fi
  log "downloading $url"
  curl -fsSL "$url" -o "$dest"
}

install_oh_my_zsh() {
  if [[ -d "$HOME/.oh-my-zsh" ]]; then
    log "oh-my-zsh already installed"
    return
  fi
  log "installing oh-my-zsh"
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
}

install_p10k() {
  if [[ -d "$HOME/powerlevel10k" ]]; then
    log "powerlevel10k already installed"
    return
  fi
  log "cloning powerlevel10k"
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$HOME/powerlevel10k"
}

install_tpm() {
  if [[ -d "$HOME/.tmux/plugins/tpm" ]]; then
    log "tpm already installed"
    return
  fi
  log "cloning tpm"
  git clone --depth=1 https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
}

install_eza() {
  if have eza; then
    log "eza already installed"
    return
  fi
  local target
  case "$OS" in
    mac)   target="${ARCH}-apple-darwin" ;;
    linux|wsl) target="${ARCH}-unknown-linux-gnu" ;;
    *) warn "unsupported OS for eza install"; MANUAL_STEPS+=("eza: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "eza-community/eza" "eza_${target}\.tar\.gz$" "$tmpdir/eza.tar.gz"; then
    tar -xzf "$tmpdir/eza.tar.gz" -C "$tmpdir"
    mv "$tmpdir/eza" "$LOCAL_BIN/eza"
    chmod +x "$LOCAL_BIN/eza"
    log "installed eza -> $LOCAL_BIN/eza"
  else
    MANUAL_STEPS+=("eza: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_wezterm() {
  local tmpdir
  case "$OS" in
    mac)
      if [[ -d "$HOME/Applications/WezTerm.app" || -d "/Applications/WezTerm.app" ]]; then
        log "WezTerm.app already installed"
      else
        tmpdir=$(mktemp -d)
        if download_release_asset "wezterm/wezterm" "WezTerm-macos-.*\.zip$" "$tmpdir/wezterm.zip"; then
          unzip -q "$tmpdir/wezterm.zip" -d "$tmpdir"
          mkdir -p "$HOME/Applications"
          mv "$tmpdir"/WezTerm.app "$HOME/Applications/WezTerm.app"
          log "installed WezTerm.app -> $HOME/Applications/WezTerm.app"
        else
          MANUAL_STEPS+=("WezTerm: no matching release asset found, install manually")
        fi
        rm -rf "$tmpdir"
      fi
      ;;
    linux)
      if have wezterm || [[ -x "$LOCAL_BIN/wezterm" ]]; then
        log "wezterm already installed"
      else
        mkdir -p "$LOCAL_BIN"
        if download_release_asset "wezterm/wezterm" "\.AppImage$" "$LOCAL_BIN/wezterm"; then
          chmod +x "$LOCAL_BIN/wezterm"
          log "installed wezterm AppImage -> $LOCAL_BIN/wezterm"
        else
          MANUAL_STEPS+=("wezterm: no matching AppImage release asset found, install manually")
        fi
      fi
      ;;
    wsl)
      log "skipping WezTerm app install under WSL (no GUI here; install WezTerm on Windows and symlink config for reference only)"
      ;;
    *)
      warn "unsupported OS for wezterm install"
      MANUAL_STEPS+=("wezterm: install manually (unsupported OS)")
      ;;
  esac
}

check_manual_tool() {
  local cmd="$1" desc="$2"
  if have "$cmd"; then
    log "$cmd already installed"
  else
    MANUAL_STEPS+=("$desc")
  fi
}

log "detected OS=$OS ARCH=$ARCH"

install_oh_my_zsh
install_p10k
link "$REPO_ROOT/config/zsh/zshrc" "$HOME/.zshrc"

check_manual_tool tmux "tmux: not found. No portable curl install across distros — install via your package manager (apt/dnf/pacman on Linux; on Mac use MacPorts, a manual download, or another non-brew method)."
install_tpm
link "$REPO_ROOT/config/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf"

check_manual_tool vim "vim: not found. No portable curl install across distros — install via your package manager."
link "$REPO_ROOT/config/vim/vimrc" "$HOME/.vimrc"

install_eza

install_wezterm
link "$REPO_ROOT/config/wezterm/wezterm.lua" "$HOME/.config/wezterm/wezterm.lua"

link "$REPO_ROOT/config/herdr/config.toml" "$HOME/.config/herdr/config.toml"

echo
log "done"
if [[ ${#MANUAL_STEPS[@]} -gt 0 ]]; then
  echo
  echo "Manual steps still needed:"
  for step in "${MANUAL_STEPS[@]}"; do
    echo "  - $step"
  done
fi
