#!/usr/bin/env bash
# Bootstraps this dotfiles repo onto a fresh Mac/Linux/WSL machine.
# Brew-aware, not brew-dependent: when brew is on PATH, each tool installs
# via `brew install` (simpler, handles cases curl can't — e.g. eza has no
# macOS release binary upstream, only a brew formula). When it isn't, each
# tool falls back to curl (prebuilt binaries / official install scripts) or
# git clone. Safe to re-run — every step is idempotent.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCAL_BIN="$HOME/.local/bin"
MANUAL_STEPS=()

log()  { printf '==> %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }

have() { command -v "$1" >/dev/null 2>&1; }

# If $1 is already on PATH, no-op. Otherwise install it via `brew install $2`
# when brew is available, falling back to $3 (a function implementing a
# curl/git-clone install, or recording a MANUAL_STEPS entry) when it isn't.
install_via_brew_or() {
  local cmd="$1" brew_pkg="$2" fallback_fn="$3"
  if have "$cmd"; then
    log "$cmd already installed"
    return
  fi
  if have brew; then
    log "installing $cmd via brew"
    brew install "$brew_pkg"
    return
  fi
  "$fallback_fn"
}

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

install_eza() { install_via_brew_or eza eza install_eza_curl; }
install_eza_curl() {
  if [[ "$OS" == "mac" ]]; then
    MANUAL_STEPS+=("eza: eza-community/eza ships no macOS release binary and brew is unavailable; install via 'cargo install eza' (requires rustup) or another non-brew method")
    return
  fi
  local rust_arch target
  case "$ARCH" in
    arm64)  rust_arch="aarch64" ;;
    x86_64) rust_arch="x86_64" ;;
    *) warn "unsupported arch for eza install"; MANUAL_STEPS+=("eza: install manually (unsupported arch)"); return ;;
  esac
  case "$OS" in
    linux|wsl) target="${rust_arch}-unknown-linux-gnu" ;;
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

install_fd() { install_via_brew_or fd fd install_fd_curl; }
install_fd_curl() {
  local rust_arch target
  case "$ARCH" in
    arm64)  rust_arch="aarch64" ;;
    x86_64) rust_arch="x86_64" ;;
    *) warn "unsupported arch for fd install"; MANUAL_STEPS+=("fd: install manually (unsupported arch)"); return ;;
  esac
  case "$OS" in
    mac)   target="${rust_arch}-apple-darwin" ;;
    linux) target="${rust_arch}-unknown-linux-gnu" ;;
    *) warn "unsupported OS for fd install"; MANUAL_STEPS+=("fd: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "sharkdp/fd" "fd-v[0-9.]+-${target}\.tar\.gz$" "$tmpdir/fd.tar.gz"; then
    tar -xzf "$tmpdir/fd.tar.gz" -C "$tmpdir"
    mv "$tmpdir"/fd-v*-"${target}"/fd "$LOCAL_BIN/fd"
    chmod +x "$LOCAL_BIN/fd"
    log "installed fd -> $LOCAL_BIN/fd"
  else
    MANUAL_STEPS+=("fd: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_ripgrep() { install_via_brew_or rg ripgrep install_ripgrep_curl; }
install_ripgrep_curl() {
  local rust_arch target
  case "$ARCH" in
    arm64)  rust_arch="aarch64" ;;
    x86_64) rust_arch="x86_64" ;;
    *) warn "unsupported arch for ripgrep install"; MANUAL_STEPS+=("ripgrep: install manually (unsupported arch)"); return ;;
  esac
  case "$OS" in
    mac)   target="${rust_arch}-apple-darwin" ;;
    linux) target="${rust_arch}-unknown-linux-gnu" ;;
    *) warn "unsupported OS for ripgrep install"; MANUAL_STEPS+=("ripgrep: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "BurntSushi/ripgrep" "ripgrep-[0-9.]+-${target}\.tar\.gz$" "$tmpdir/rg.tar.gz"; then
    tar -xzf "$tmpdir/rg.tar.gz" -C "$tmpdir"
    mv "$tmpdir"/ripgrep-*-"${target}"/rg "$LOCAL_BIN/rg"
    chmod +x "$LOCAL_BIN/rg"
    log "installed ripgrep -> $LOCAL_BIN/rg"
  else
    MANUAL_STEPS+=("ripgrep: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_bat() { install_via_brew_or bat bat install_bat_curl; }
install_bat_curl() {
  local rust_arch target
  case "$ARCH" in
    arm64)  rust_arch="aarch64" ;;
    x86_64) rust_arch="x86_64" ;;
    *) warn "unsupported arch for bat install"; MANUAL_STEPS+=("bat: install manually (unsupported arch)"); return ;;
  esac
  case "$OS" in
    mac)   target="${rust_arch}-apple-darwin" ;;
    linux) target="${rust_arch}-unknown-linux-gnu" ;;
    *) warn "unsupported OS for bat install"; MANUAL_STEPS+=("bat: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "sharkdp/bat" "bat-v[0-9.]+-${target}\.tar\.gz$" "$tmpdir/bat.tar.gz"; then
    tar -xzf "$tmpdir/bat.tar.gz" -C "$tmpdir"
    mv "$tmpdir"/bat-v*-"${target}"/bat "$LOCAL_BIN/bat"
    chmod +x "$LOCAL_BIN/bat"
    log "installed bat -> $LOCAL_BIN/bat"
  else
    MANUAL_STEPS+=("bat: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_fzf() { install_via_brew_or fzf fzf install_fzf_curl; }
install_fzf_curl() {
  local target
  case "$OS" in
    mac)   target="darwin_${ARCH}" ;;
    linux) target="linux_${ARCH}" ;;
    *) warn "unsupported OS for fzf install"; MANUAL_STEPS+=("fzf: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "junegunn/fzf" "fzf-[0-9.]+-${target}\.tar\.gz$" "$tmpdir/fzf.tar.gz"; then
    tar -xzf "$tmpdir/fzf.tar.gz" -C "$tmpdir"
    mv "$tmpdir/fzf" "$LOCAL_BIN/fzf"
    chmod +x "$LOCAL_BIN/fzf"
    log "installed fzf -> $LOCAL_BIN/fzf"
  else
    MANUAL_STEPS+=("fzf: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_lazygit() { install_via_brew_or lazygit lazygit install_lazygit_curl; }
install_lazygit_curl() {
  local target
  case "$OS" in
    mac)   target="darwin_${ARCH}" ;;
    linux) target="linux_${ARCH}" ;;
    *) warn "unsupported OS for lazygit install"; MANUAL_STEPS+=("lazygit: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "jesseduffield/lazygit" "lazygit_[0-9.]+_${target}\.tar\.gz$" "$tmpdir/lazygit.tar.gz"; then
    tar -xzf "$tmpdir/lazygit.tar.gz" -C "$tmpdir"
    mv "$tmpdir/lazygit" "$LOCAL_BIN/lazygit"
    chmod +x "$LOCAL_BIN/lazygit"
    log "installed lazygit -> $LOCAL_BIN/lazygit"
  else
    MANUAL_STEPS+=("lazygit: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_tree_sitter_cli() { install_via_brew_or tree-sitter tree-sitter install_tree_sitter_cli_curl; }
install_tree_sitter_cli_curl() {
  local ts_arch target
  case "$ARCH" in
    arm64)  ts_arch="arm64" ;;
    x86_64) ts_arch="x64" ;;
    *) warn "unsupported arch for tree-sitter CLI install"; MANUAL_STEPS+=("tree-sitter CLI: install manually (unsupported arch)"); return ;;
  esac
  case "$OS" in
    mac)   target="macos-${ts_arch}" ;;
    linux) target="linux-${ts_arch}" ;;
    *) warn "unsupported OS for tree-sitter CLI install"; MANUAL_STEPS+=("tree-sitter CLI: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "tree-sitter/tree-sitter" "tree-sitter-${target}\.gz$" "$tmpdir/tree-sitter.gz"; then
    gunzip -c "$tmpdir/tree-sitter.gz" > "$LOCAL_BIN/tree-sitter"
    chmod +x "$LOCAL_BIN/tree-sitter"
    log "installed tree-sitter CLI -> $LOCAL_BIN/tree-sitter"
  else
    MANUAL_STEPS+=("tree-sitter CLI: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

# Installs the 4 MesloLGS Nerd Font Mono weights wezterm.lua names
# (config.font = wezterm.font("MesloLGS Nerd Font Mono")). Pulled from the
# upstream nerd-fonts Meslo package rather than the plain Meslo release,
# since that's the patched family wezterm.lua actually asks for.
install_meslo_nerd_font() {
  local font_dir
  case "$OS" in
    mac)       font_dir="$HOME/Library/Fonts" ;;
    linux|wsl) font_dir="$HOME/.local/share/fonts" ;;
    *) warn "unsupported OS for Meslo Nerd Font install"; MANUAL_STEPS+=("Meslo Nerd Font: install manually (unsupported OS)"); return ;;
  esac
  if ls "$font_dir"/MesloLGSNerdFontMono-Regular.ttf >/dev/null 2>&1; then
    log "Meslo Nerd Font Mono already installed"
    return
  fi
  if [[ "$OS" == "mac" ]] && have brew; then
    log "installing Meslo Nerd Font Mono via brew"
    brew install --cask font-meslo-lg-nerd-font
    return
  fi
  mkdir -p "$font_dir"
  local tmpdir
  tmpdir=$(mktemp -d)
  if curl -fsSL -o "$tmpdir/Meslo.zip" "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Meslo.zip"; then
    if unzip -q -o "$tmpdir/Meslo.zip" "MesloLGSNerdFontMono-*.ttf" -d "$tmpdir"; then
      mv "$tmpdir"/MesloLGSNerdFontMono-*.ttf "$font_dir/"
      if [[ "$OS" != "mac" ]] && have fc-cache; then
        fc-cache -f "$font_dir" >/dev/null 2>&1
      fi
      log "installed MesloLGS Nerd Font Mono -> $font_dir"
    else
      MANUAL_STEPS+=("Meslo Nerd Font: downloaded zip did not contain the expected files, install manually")
    fi
  else
    MANUAL_STEPS+=("Meslo Nerd Font: download failed, install manually from https://github.com/ryanoasis/nerd-fonts/releases")
  fi
  rm -rf "$tmpdir"
}

# Terminal.app (macOS's default terminal) doesn't read wezterm.lua, and has
# no config file of its own to link — its profile settings live in a binary
# plist, only settable through its own AppleScript dictionary. Without this,
# eza/p10k/Diffview icons render as tofu boxes for anyone not using WezTerm.
install_terminal_app_font() {
  [[ "$OS" == "mac" ]] || return 0
  local profile
  profile=$(defaults read com.apple.Terminal "Default Window Settings" 2>/dev/null) || return 0
  [[ -n "$profile" ]] || return 0
  local current_font
  current_font=$(osascript -e "tell application \"Terminal\" to get font name of settings set \"$profile\"" 2>/dev/null || true)
  if [[ "$current_font" == "MesloLGSNFM-Regular" ]]; then
    log "Terminal.app font already set to MesloLGS Nerd Font Mono"
    return
  fi
  log "setting Terminal.app's \"$profile\" profile font to MesloLGS Nerd Font Mono"
  if ! osascript -e "tell application \"Terminal\" to set font name of settings set \"$profile\" to \"MesloLGS Nerd Font Mono\"" >/dev/null 2>&1; then
    MANUAL_STEPS+=("Terminal.app: could not set font automatically, set it manually to MesloLGS Nerd Font Mono in Preferences > Profiles > Text")
  fi
}

install_wezterm() {
  local tmpdir
  case "$OS" in
    mac)
      if [[ -d "$HOME/Applications/WezTerm.app" || -d "/Applications/WezTerm.app" ]]; then
        log "WezTerm.app already installed"
      elif have brew; then
        log "installing wezterm via brew"
        brew install --cask wezterm
      else
        tmpdir=$(mktemp -d)
        if download_release_asset "wezterm/wezterm" "WezTerm-macos-.*\.zip$" "$tmpdir/wezterm.zip"; then
          unzip -q "$tmpdir/wezterm.zip" -d "$tmpdir"
          # The zip extracts WezTerm.app into a release-named subfolder, not
          # directly into $tmpdir, so locate it instead of assuming the path.
          local app_path
          app_path=$(find "$tmpdir" -maxdepth 2 -name "WezTerm.app" -print -quit)
          if [[ -z "$app_path" ]]; then
            warn "WezTerm.app not found inside downloaded zip"
            MANUAL_STEPS+=("WezTerm: downloaded zip did not contain WezTerm.app, install manually")
          else
            mkdir -p "$HOME/Applications"
            mv "$app_path" "$HOME/Applications/WezTerm.app"
            log "installed WezTerm.app -> $HOME/Applications/WezTerm.app"
          fi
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

install_neovim() { install_via_brew_or nvim neovim install_neovim_curl; }
install_neovim_curl() {
  local target
  case "$OS" in
    mac)   target="macos-${ARCH}" ;;
    linux) target="linux-${ARCH}" ;;
    *) warn "unsupported OS for neovim install"; MANUAL_STEPS+=("neovim: install manually (unsupported OS)"); return ;;
  esac
  mkdir -p "$HOME/.local/opt" "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if download_release_asset "neovim/neovim" "nvim-${target}\.tar\.gz$" "$tmpdir/nvim.tar.gz"; then
    tar -xzf "$tmpdir/nvim.tar.gz" -C "$tmpdir"
    rm -rf "$HOME/.local/opt/nvim-${target}"
    mv "$tmpdir/nvim-${target}" "$HOME/.local/opt/nvim-${target}"
    ln -sf "$HOME/.local/opt/nvim-${target}/bin/nvim" "$LOCAL_BIN/nvim"
    log "installed neovim -> $LOCAL_BIN/nvim"
  else
    MANUAL_STEPS+=("neovim: no matching release asset found, install manually")
  fi
  rm -rf "$tmpdir"
}

install_go() { install_via_brew_or go go install_go_curl; }
install_go_curl() {
  local go_arch target
  case "$ARCH" in
    arm64)  go_arch="arm64" ;;
    x86_64) go_arch="amd64" ;;
    *) warn "unsupported arch for go install"; MANUAL_STEPS+=("go: install manually (unsupported arch)"); return ;;
  esac
  case "$OS" in
    mac)       target="darwin-${go_arch}" ;;
    linux|wsl) target="linux-${go_arch}" ;;
    *) warn "unsupported OS for go install"; MANUAL_STEPS+=("go: install manually (unsupported OS)"); return ;;
  esac
  local version
  version=$(curl -fsSL "https://go.dev/dl/?mode=json" | grep -m1 -oE '"version": *"[^"]+"' | cut -d'"' -f4)
  if [[ -z "$version" ]]; then
    warn "could not determine latest go version"
    MANUAL_STEPS+=("go: could not determine latest version, install manually")
    return
  fi
  mkdir -p "$HOME/.local/opt" "$LOCAL_BIN"
  local tmpdir
  tmpdir=$(mktemp -d)
  if curl -fsSL -o "$tmpdir/go.tar.gz" "https://go.dev/dl/${version}.${target}.tar.gz"; then
    tar -xzf "$tmpdir/go.tar.gz" -C "$tmpdir"
    rm -rf "$HOME/.local/opt/go"
    mv "$tmpdir/go" "$HOME/.local/opt/go"
    ln -sf "$HOME/.local/opt/go/bin/go" "$LOCAL_BIN/go"
    ln -sf "$HOME/.local/opt/go/bin/gofmt" "$LOCAL_BIN/gofmt"
    log "installed go $version -> $LOCAL_BIN/go"
  else
    MANUAL_STEPS+=("go: download failed for $version.$target, install manually")
  fi
  rm -rf "$tmpdir"
}

# nvm is a sourced shell function, not a PATH binary, so presence is checked
# by looking for nvm.sh in any of its install locations rather than `have`.
install_nvm() {
  local p
  for p in \
    "/opt/homebrew/opt/nvm/nvm.sh" \
    "/usr/local/opt/nvm/nvm.sh" \
    "/home/linuxbrew/.linuxbrew/opt/nvm/nvm.sh" \
    "$HOME/.nvm/nvm.sh"
  do
    if [[ -s "$p" ]]; then
      log "nvm already installed"
      return
    fi
  done
  if have brew; then
    log "installing nvm via brew"
    brew install nvm
    return
  fi
  install_nvm_curl
}
install_nvm_curl() {
  local tag
  tag=$(curl -fsSL "https://api.github.com/repos/nvm-sh/nvm/releases/latest" | grep -m1 -oE '"tag_name": *"[^"]+"' | cut -d'"' -f4)
  if [[ -z "$tag" ]]; then
    warn "could not determine latest nvm version"
    MANUAL_STEPS+=("nvm: could not determine latest version, install manually")
    return
  fi
  log "installing nvm $tag"
  # PROFILE=/dev/null stops nvm's installer from appending its own sourcing
  # lines to ~/.zshrc — this repo's zshrc already sources nvm itself.
  PROFILE=/dev/null bash -c "$(curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${tag}/install.sh")"
  log "installed nvm -> $HOME/.nvm"
}

# `have cargo` also matches a brew-installed rust, so the generic wrapper
# works unchanged here.
install_rust() { install_via_brew_or cargo rust install_rust_curl; }
install_rust_curl() {
  log "installing rust via rustup"
  # --no-modify-path: rustup's installer otherwise appends its own sourcing
  # line directly to the live ~/.zshrc, which this repo's install overwrites
  # on every run. zshrc sources ~/.cargo/env itself instead.
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
  log "installed rust -> $HOME/.cargo"
}

install_uv() { install_via_brew_or uv uv install_uv_curl; }
install_uv_curl() {
  log "installing uv"
  curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR="$LOCAL_BIN" sh
  log "installed uv -> $LOCAL_BIN/uv"
}

install_herdr_smart_splits_plugin() {
  if ! have herdr; then
    MANUAL_STEPS+=("smart-splits-backend-herdr: herdr not found, install herdr first then run: herdr plugin install adriankarlen/smart-splits-backend-herdr --ref da1e50ae7bec7a7c2781aaf5a531eff350bdab20")
    return
  fi
  if herdr plugin list 2>/dev/null | grep -q "smart-splits-backend-herdr"; then
    log "smart-splits-backend-herdr already installed"
    return
  fi
  log "installing herdr plugin smart-splits-backend-herdr"
  herdr plugin install adriankarlen/smart-splits-backend-herdr \
    --ref da1e50ae7bec7a7c2781aaf5a531eff350bdab20 -y
}

install_tmux_manual() {
  MANUAL_STEPS+=("tmux: not found and brew unavailable. No portable curl install across distros — install via your package manager (apt/dnf/pacman on Linux; on Mac use MacPorts, a manual download, or another non-brew method).")
}

install_vim_manual() {
  MANUAL_STEPS+=("vim: not found and brew unavailable. No portable curl install across distros — install via your package manager.")
}

log "detected OS=$OS ARCH=$ARCH"

install_oh_my_zsh
install_p10k
link "$REPO_ROOT/config/zsh/zshrc" "$HOME/.zshrc"

install_via_brew_or tmux tmux install_tmux_manual
install_tpm
link "$REPO_ROOT/config/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf"

install_via_brew_or vim vim install_vim_manual
link "$REPO_ROOT/config/vim/vimrc" "$HOME/.vimrc"

install_neovim
link "$REPO_ROOT/config/nvim" "$HOME/.config/nvim"

install_go
install_nvm
install_rust
install_uv

install_eza
install_fd
install_ripgrep
install_bat
install_fzf
install_lazygit
install_tree_sitter_cli

install_meslo_nerd_font
install_terminal_app_font
install_wezterm
link "$REPO_ROOT/config/wezterm/wezterm.lua" "$HOME/.config/wezterm/wezterm.lua"

link "$REPO_ROOT/config/herdr/config.toml" "$HOME/.config/herdr/config.toml"
install_herdr_smart_splits_plugin

for script in nvim-jump review aws-login; do
  chmod +x "$REPO_ROOT/bin/$script"
  link "$REPO_ROOT/bin/$script" "$LOCAL_BIN/$script"
done

echo
log "done"
if [[ ${#MANUAL_STEPS[@]} -gt 0 ]]; then
  echo
  echo "Manual steps still needed:"
  for step in "${MANUAL_STEPS[@]}"; do
    echo "  - $step"
  done
fi
