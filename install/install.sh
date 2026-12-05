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
  if [[ "$OS" == "mac" ]]; then
    MANUAL_STEPS+=("eza: eza-community/eza ships no macOS release binary; install via 'cargo install eza' (requires rustup) or another non-brew method")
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

install_fd() {
  if have fd; then
    log "fd already installed"
    return
  fi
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

install_ripgrep() {
  if have rg; then
    log "ripgrep already installed"
    return
  fi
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

install_fzf() {
  if have fzf; then
    log "fzf already installed"
    return
  fi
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

install_lazygit() {
  if have lazygit; then
    log "lazygit already installed"
    return
  fi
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

install_tree_sitter_cli() {
  if have tree-sitter; then
    log "tree-sitter CLI already installed"
    return
  fi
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

install_neovim() {
  if have nvim; then
    log "neovim already installed"
    return
  fi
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

install_neovim
link "$REPO_ROOT/config/nvim" "$HOME/.config/nvim"

install_eza
install_fd
install_ripgrep
install_fzf
install_lazygit
install_tree_sitter_cli

install_meslo_nerd_font
install_wezterm
link "$REPO_ROOT/config/wezterm/wezterm.lua" "$HOME/.config/wezterm/wezterm.lua"

link "$REPO_ROOT/config/herdr/config.toml" "$HOME/.config/herdr/config.toml"
install_herdr_smart_splits_plugin

for script in nvim-jump review; do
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
