#!/usr/bin/env bash
# install.sh: turn a fresh, minimal Arch install into the full Mango desktop
# from this repo. Run it as your normal user (not root), from a TTY:
#
#   sudo pacman -Syu --needed git github-cli
#   gh auth login -h github.com -p https -w && gh auth setup-git
#   git clone https://github.com/sami-punhing/dotfiles ~/dotfiles
#   ~/dotfiles/install.sh
#
# What it does, in order (safe to run again; it skips what is already done):
#   1. pacman: colour + parallel downloads, full update, base tools
#   2. yay (AUR helper), built from the AUR
#   3. every package in packages/pacman.txt and packages/aur.txt, plus a few
#      the rice needs that the lists miss; repo packages go through pacman,
#      the rest through yay, one at a time so one broken AUR package can't
#      stop the others
#   4. paths: if your user isn't "punhing", configs pointing at
#      /home/punhing are changed to your home folder
#   5. links every config into ~ with `dots link` (files in the way go to
#      ~/.dots-conflicts/) and applies the theme (Monochrome by default)
#   6. finds the music SD card (the one with a Music folder) and mounts it
#      at /mnt/sd at every boot
#   7. fish as your shell, services (NetworkManager, Bluetooth, power
#      profiles, ly login screen, PipeWire, MPD), zram swap
#   8. tells you what failed, if anything, and what's left: reboot, pick
#      Mango on the login screen
#
# Options:
#   --theme NAME    theme to start with (monochrome, gruvbox, catppuccin, everforest, red)
#   --no-fish       keep your current login shell
#   --no-reboot     don't offer to reboot at the end
#   -y, --yes       don't ask anything

set -uo pipefail

repo=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
theme_name="" want_fish=1 offer_reboot=1 yes=0
while (($#)); do
    case $1 in
        --theme) theme_name=${2:-}; shift ;;
        --theme=*) theme_name=${1#*=} ;;
        --no-fish) want_fish=0 ;;
        --no-reboot) offer_reboot=0 ;;
        -y|--yes) yes=1 ;;
        -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "install.sh: unknown option $1 (see --help)" >&2; exit 1 ;;
    esac
    shift
done

log="$HOME/install-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$log") 2>&1

bold=$'\033[1m' red=$'\033[31m' yellow=$'\033[33m' green=$'\033[32m' off=$'\033[0m'
step() { printf '\n%s==> %s%s\n' "$bold" "$*" "$off"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '%s    warning: %s%s\n' "$yellow" "$*" "$off"; problems+=("$*"); }
fail() { printf '%sinstall.sh: %s%s\n' "$red" "$*" "$off"; exit 1; }
ask() {
    ((yes)) && return 0
    local reply
    read -r -p "    $1 [Y/n] " reply </dev/tty || return 1
    [[ -z $reply || $reply == [yY]* ]]
}
problems=()

# --- 0. checks ----------------------------------------------------------------

[[ $EUID -ne 0 ]] || fail "run this as your normal user, not root (it uses sudo itself)."
[[ -f /etc/arch-release ]] || fail "this is for Arch Linux."
command -v sudo >/dev/null || fail "sudo is missing. As root: pacman -S sudo, then add your user to the wheel group."
[[ -d $repo/home && -f $repo/packages/pacman.txt ]] || fail "run the install.sh inside the dotfiles repo."

step "Asking for your password once (sudo)"
sudo -v || fail "sudo did not work for $USER."
# Keep sudo alive until this script ends (AUR builds can take a while).
( while kill -0 $$ 2>/dev/null; do sudo -n true; sleep 50; done ) 2>/dev/null &

info "Repo: $repo"
info "Log:  $log"

# --- 1. pacman ----------------------------------------------------------------

step "Setting up pacman and updating the system"
if ! grep -q '^Color' /etc/pacman.conf; then
    sudo sed -i 's/^#Color/Color/' /etc/pacman.conf
fi
if ! grep -q '^ParallelDownloads' /etc/pacman.conf; then
    sudo sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 5/' /etc/pacman.conf
fi
sudo pacman -Syu --noconfirm --needed base-devel git github-cli stow fzf pacman-contrib ||
    fail "pacman could not update the system. Check your internet, then run this again."

# --- 2. yay ---------------------------------------------------------------------

step "AUR helper (yay)"
if command -v yay >/dev/null; then
    info "yay is already installed."
else
    build=$(mktemp -d)
    if git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$build/yay-bin" &&
        (cd "$build/yay-bin" && makepkg -si --noconfirm); then
        info "yay installed."
    else
        fail "could not build yay. Run this again; if it keeps failing, check https://aur.archlinux.org is reachable."
    fi
    rm -rf "$build"
fi

# --- 3. packages ----------------------------------------------------------------

step "Installing the rice's packages"

# Already set up by archinstall, or replaced below: never reinstalled here, so
# a different kernel, CPU or bootloader choice is left alone.
skip_re='^(base|linux|linux-lts|linux-zen|linux-firmware|linux-headers|intel-ucode|amd-ucode|efibootmgr|mkinitcpio|grub|.*-debug|yay|paru)$'
# Swapped for a faster or more reliable package that does the same job.
declare -A swap=(
    [papirus-icon-theme-git]=papirus-icon-theme   # same icons, no git build
)
# Needed by the configs and scripts but missing from the lists.
extra=(
    bluez                    # bluez-utils alone doesn't run Bluetooth
    pipewire-jack            # qtractor and yoshimi need JACK; PipeWire provides it
    noto-fonts noto-fonts-emoji
    papirus-icon-theme       # folder icons the theme recolours
    adw-gtk-theme qt6ct      # GTK and Qt theming
    cava                     # rmpc's visualiser config
    mpdscribble              # lastfm-setup
    paru-bin                 # the shell aliases use paru
)

want=()
while IFS= read -r p; do
    p=${p%%#*}; p=${p//[[:space:]]/}
    [[ -z $p || $p =~ $skip_re ]] && continue
    want+=("${swap[$p]:-$p}")
done < <(cat "$repo/packages/pacman.txt" "$repo/packages/aur.txt" 2>/dev/null)
want+=("${extra[@]}")
mapfile -t want < <(printf '%s\n' "${want[@]}" | sort -u)

# Split by where each package comes from.
mapfile -t in_repos < <(pacman -Slq | sort -u)
declare -A official=()
for p in "${in_repos[@]}"; do official[$p]=1; done
repo_pkgs=() aur_pkgs=()
for p in "${want[@]}"; do
    if [[ -n ${official[$p]:-} ]]; then repo_pkgs+=("$p"); else aur_pkgs+=("$p"); fi
done

info "${#repo_pkgs[@]} from the Arch repos, ${#aur_pkgs[@]} from the AUR."
if ! sudo pacman -S --noconfirm --needed "${repo_pkgs[@]}"; then
    warn "pacman could not install everything at once; trying one by one."
    for p in "${repo_pkgs[@]}"; do
        pacman -Qq "$p" >/dev/null 2>&1 && continue
        sudo pacman -S --noconfirm --needed "$p" || warn "could not install $p (Arch repos)"
    done
fi

for p in "${aur_pkgs[@]}"; do
    if pacman -Qq "$p" >/dev/null 2>&1; then continue; fi
    # paru-bin and yay-bin provide paru and yay: already there counts.
    if [[ $p == *-bin ]] && pacman -Qq "${p%-bin}" >/dev/null 2>&1; then continue; fi
    info "AUR: $p"
    yay -S --needed --noconfirm --answerdiff None --answerclean None --removemake "$p" ||
        warn "could not install $p (AUR); try later: yay -S $p"
done

# --- 4. paths -------------------------------------------------------------------

if [[ $HOME != /home/punhing ]]; then
    step "Pointing configs at $HOME (your user isn't punhing)"
    while IFS= read -r f; do
        sed -i "s|/home/punhing|$HOME|g" "$f"
        info "${f#"$repo"/}"
    done < <(grep -rl --exclude-dir=.git '/home/punhing' "$repo/home" 2>/dev/null)
    info "Saved by your next 'dots save'."
fi

# --- 4b. git identity ------------------------------------------------------------

# Every `dots save` is a git commit, which needs a name and email. Take them
# from the GitHub account gh is signed in to (GitHub's private no-reply email).
if [[ -z $(git config --global user.email) ]]; then
    step "Git name and email (for dots save)"
    if IFS=$'\t' read -r gh_login gh_id gh_name < <(
        gh api user --jq '[.login, (.id|tostring), (.name // "")] | @tsv' 2>/dev/null) && [[ -n $gh_login ]]; then
        git config --global user.name "${gh_name:-$gh_login}"
        git config --global user.email "$gh_id+$gh_login@users.noreply.github.com"
        info "$(git config --global user.name) <$(git config --global user.email)>"
    else
        info "Not signed in to GitHub yet; dots sets it on the first save."
    fi
fi

# --- 5. configs and theme -----------------------------------------------------

step "Linking every config into your home folder"
dots="$repo/home/bin/.local/bin/dots"
chmod +x "$repo"/home/bin/.local/bin/* 2>/dev/null
find "$repo/home/mango/.config/mango/scripts" -type f -exec chmod +x {} + 2>/dev/null
chmod +x "$repo/home/rofi/.config/rofi/rofi-theme.sh" 2>/dev/null
"$dots" link || warn "dots link had trouble; run it again: ~/.local/bin/dots link"

if [[ -n $theme_name ]]; then
    step "Theme: $theme_name"
    "$HOME/.local/bin/theme" "$theme_name" || warn "could not apply $theme_name; run: theme monochrome"
elif [[ ! -s $HOME/.config/current-theme ]]; then
    "$HOME/.local/bin/theme" monochrome >/dev/null || warn "could not apply the theme; run: theme monochrome"
fi
info "Theme: $(cat "$HOME/.config/current-theme" 2>/dev/null || echo none). Change it later with Super+T or: theme <name>"

# Folders the configs expect.
mkdir -p "$HOME/Pictures/Screenshots" "$HOME/.config/mpd/playlists" "$HOME/.local/state"
command -v xdg-user-dirs-update >/dev/null && xdg-user-dirs-update

# --- 5b. music SD card ----------------------------------------------------------

# MPD and rmpc read music from /mnt/sd/Music. Find the card (the partition,
# not on the system disk, that has a Music folder at its top), and mount it
# there at every boot by its UUID, so it works in any slot. nofail: the PC
# still boots without the card.
step "Music SD card (/mnt/sd)"
mount_sd() {
    if grep -qE '^[^#]+[[:space:]]/mnt/sd[[:space:]]' /etc/fstab; then
        info "already in /etc/fstab."
        sudo mount /mnt/sd 2>/dev/null
        return 0
    fi
    local root_disk dev type fs found="" found_fs="" probe opts uuid
    root_disk=$(lsblk -no PKNAME "$(findmnt -no SOURCE / | sed 's/\[.*//')" 2>/dev/null | head -1)
    probe=$(mktemp -d)
    while read -r dev type fs; do
        [[ $type == part || $type == disk ]] || continue
        [[ -n $fs && $fs != swap && $fs != crypto_LUKS && $fs != LVM2_member ]] || continue
        [[ -n $root_disk && $(lsblk -no PKNAME "$dev" 2>/dev/null) == "$root_disk" ]] && continue
        [[ $dev == /dev/$root_disk ]] && continue
        if findmnt -rno TARGET "$dev" >/dev/null 2>&1; then
            [[ -d $(findmnt -rno TARGET "$dev" | head -1)/Music ]] && { found=$dev found_fs=$fs; break; }
            continue
        fi
        if sudo mount -o ro "$dev" "$probe" 2>/dev/null; then
            [[ -d $probe/Music ]] && { found=$dev found_fs=$fs; }
            sudo umount "$probe"
            [[ -n $found ]] && break
        fi
    done < <(lsblk -rpno NAME,TYPE,FSTYPE)
    rmdir "$probe" 2>/dev/null
    if [[ -z $found ]]; then
        warn "no SD card with a Music folder found; put the card in and run ./install.sh again"
        return 0
    fi
    uuid=$(lsblk -no UUID "$found" | head -1)
    [[ -n $uuid ]] || { warn "$found has no UUID; mount it by hand at /mnt/sd"; return 0; }
    case $found_fs in
        vfat|exfat) opts="rw,uid=$(id -u),gid=$(id -g),umask=022" ;;
        ntfs|ntfs3) found_fs=ntfs3; opts="rw,uid=$(id -u),gid=$(id -g),umask=022" ;;
        *) opts="rw" ;;
    esac
    opts="$opts,nofail,x-systemd.device-timeout=5s"
    info "found $found ($found_fs, $(lsblk -dno SIZE "$found" | tr -d ' ')) with a Music folder."
    sudo mkdir -p /mnt/sd
    printf '\n# Music SD card (added by dotfiles install.sh)\nUUID=%s  /mnt/sd  %s  %s  0 0\n' \
        "$uuid" "$found_fs" "$opts" | sudo tee -a /etc/fstab >/dev/null
    sudo systemctl daemon-reload
    findmnt -rno TARGET "$found" | grep -qx /mnt/sd || {
        findmnt -rno TARGET "$found" >/dev/null 2>&1 && sudo umount "$found"
        sudo mount /mnt/sd
    } && info "mounted at /mnt/sd, and will be at every boot." ||
        warn "added /mnt/sd to /etc/fstab but could not mount it now; it should mount after reboot"
}
mount_sd

# --- 6. shell, services, swap ---------------------------------------------------

if ((want_fish)) && [[ -x /usr/bin/fish && $(getent passwd "$USER" | cut -d: -f7) != /usr/bin/fish ]]; then
    step "Making fish your shell"
    grep -qx /usr/bin/fish /etc/shells || echo /usr/bin/fish | sudo tee -a /etc/shells >/dev/null
    sudo chsh -s /usr/bin/fish "$USER" || warn "could not switch to fish; run: chsh -s /usr/bin/fish"
fi

step "Services"
unit_exists() { systemctl list-unit-files "$1" --no-legend 2>/dev/null | grep -q .; }
enable_sys() {
    unit_exists "$1" || { warn "service $1 not found (is its package installed?)"; return; }
    sudo systemctl enable "$1" >/dev/null 2>&1 && info "on at boot: $1" || warn "could not enable $1"
}

# Network: NetworkManager (the Waybar network menu uses nmcli). Other network
# managers fight it, so they are turned off; this takes effect at reboot, so
# the connection this script is using stays up.
for other in iwd.service systemd-networkd.service; do
    if systemctl is-enabled -q "$other" 2>/dev/null; then
        sudo systemctl disable "$other" >/dev/null 2>&1 && info "off at boot: $other (NetworkManager does this now)"
    fi
done
enable_sys NetworkManager.service
enable_sys bluetooth.service
enable_sys power-profiles-daemon.service

# Login screen: ly, on tty1 (the screen the PC boots to), in place of the
# text login there. Newer ly runs per TTY (ly@ttyN), older as ly.service.
if unit_exists 'ly@.service'; then
    # An earlier version of this script put it on tty2, where nobody sees it.
    if systemctl is-enabled -q ly@tty2.service 2>/dev/null; then
        sudo systemctl disable ly@tty2.service >/dev/null 2>&1
        sudo systemctl enable getty@tty2.service >/dev/null 2>&1
    fi
    sudo systemctl disable getty@tty1.service >/dev/null 2>&1
    enable_sys ly@tty1.service
elif unit_exists ly.service; then
    enable_sys ly.service
else
    warn "ly (login screen) is not installed; run: sudo pacman -S ly, then ./install.sh again"
fi
for dm in gdm sddm lightdm greetd; do
    systemctl is-enabled -q "$dm.service" 2>/dev/null && warn "$dm is also on; turn one off: sudo systemctl disable $dm"
done

# Your own services: sound and music. --user needs a logged-in session;
# without one, --global turns them on for every user instead.
user_units=(pipewire.socket pipewire-pulse.socket wireplumber.service mpd.service)
[[ -f /usr/lib/systemd/user/mpd-mpris.service ]] && user_units+=(mpd-mpris.service)
for u in "${user_units[@]}"; do
    if systemctl --user enable "$u" >/dev/null 2>&1 || sudo systemctl --global enable "$u" >/dev/null 2>&1; then
        info "on at login: $u"
    else
        warn "could not enable $u; after logging in: systemctl --user enable --now $u"
    fi
done

# Compressed swap in RAM: helps an older PC with little memory.
if pacman -Qq zram-generator >/dev/null 2>&1 && [[ ! -f /etc/systemd/zram-generator.conf ]]; then
    printf '[zram0]\nzram-size = min(ram / 2, 4096)\ncompression-algorithm = zstd\n' |
        sudo tee /etc/systemd/zram-generator.conf >/dev/null && info "zram swap: on at next boot"
fi

# --- 7. done ----------------------------------------------------------------------

step "Done"
if ((${#problems[@]})); then
    printf '%s    These need a look (also in %s):%s\n' "$yellow" "$log" "$off"
    printf '    - %s\n' "${problems[@]}"
    info "Running ./install.sh again retries everything that failed."
else
    printf '%s    Everything installed.%s\n' "$green" "$off"
fi
cat <<EOF

    Next:
    - Reboot. On the login screen pick "Mango" and sign in.
    - Super+T: pick a theme. Super+Shift+R: reload Mango and Waybar.
    - Last.fm scrobbling: run lastfm-setup once.
    - Music: the SD card mounts at /mnt/sd at every boot. If it wasn't found,
      put it in and run ./install.sh again.
    - Your old copies of any files that were in the way: ~/.dots-conflicts/
    - Every day: dots sync (gets David's changes, saves yours).

EOF
if ((offer_reboot)) && ((!yes)) && ask "Reboot now?"; then
    sudo systemctl reboot
fi
