# Dotfiles

`home/`, laid out like the home folder, and GNU Stow links each file into ~.
`home/kitty/.config/kitty/kitty.conf` becomes `~/.config/kitty/kitty.conf`,
a link back into this repo, so editing either edits both.

```
home/        one folder per app (bin/ holds my commands, dots included)
packages/    pacman.txt and aur.txt: what is installed
```

## The `dots` command

- `dots status`: what changed since the last save
- `dots save`: add new files, save and upload everything to GitHub
- `dots pull`: download changes made elsewhere (David's edits) and link them in
- `dots sync`: pull, then save; run this whenever you sit down
- `dots undo`: put changed files back as they were at the last save
- `dots add ~/.config/<app>`: start looking after a new app's config
- `dots link`: link everything into ~ (on a fresh install)

## On a new computer

After a minimal `archinstall` (a user with sudo is enough), log in on the
TTY and run:

```
sudo pacman -Syu --needed git github-cli
gh auth login -h github.com -p https -w && gh auth setup-git
git clone https://github.com/sami-punhing/dotfiles ~/dotfiles
~/dotfiles/install.sh
```

`gh auth login` shows a code: open https://github.com/login/device on your
phone, sign in and type it (the repo is private, so the PC needs your login).

`install.sh` installs everything the rice uses (Mango, the apps, AUR
packages through yay), links every config with `dots link`, applies the
theme, mounts the music SD card at /mnt/sd (every boot, by its UUID), makes
fish your shell and turns on the services (network, Bluetooth,
ly login screen, PipeWire, MPD). Then reboot and pick Mango. It is safe to
run again and retries whatever failed; `./install.sh --help` lists options
such as `--theme gruvbox`.

## Themes

Five fixed colour themes: Monochrome, Gruvbox (dark), Catppuccin (Mocha),
Everforest (dark) and Red (salmon on warm black, with a red sunset
wallpaper). Super+T opens the picker, or from a terminal:

```
theme                 list the themes (the active one is marked)
theme red             switch (also: monochrome, gruvbox, catppuccin, everforest)
```

A switch recolours Mango's borders, Waybar, rofi, mako, wlogout, swaylock,
kitty, btop, rmpc, GTK and Qt apps, and the Papirus folder icons, and puts up
the first wallpaper in `~/Pictures/Wallpapers/<theme>/` (drop pictures into
those folders; an empty folder keeps the current wallpaper). Running apps
reload; GTK and Qt apps change when reopened.

- `home/theme-switcher/.config/theme-switcher/palettes/`: one file per theme,
  lines of `name = #hex`. A new palette file is a new theme.
- `home/theme-switcher/.config/theme-switcher/templates/`: shaped like the
  home folder; each file is written to the same place in `~` with the colours
  filled in. Those written files are not in the repo (`dots` leaves them out).
- `home/bin/.local/bin/theme`: the switcher itself.

After the first `dots pull` with the switcher, run `theme monochrome` once so
the colour files exist again. Needs `adw-gtk-theme` (GTK 3 apps follow the
colours) and `qt6ct` (Qt apps), both in `packages/pacman.txt`.

## Wi-Fi and Bluetooth panel

`connect-panel` (in `home/bin/.local/bin/`, a copy of David's) drops down
under the bar, top right: networks and devices update live, passwords are
typed in place, and the ⋯ button on a saved one has its options (Forget,
Auto-connect, details).

```
connect-panel wifi        Wi-Fi panel     (Super+Shift+W, or click the bar's Wi-Fi icon)
connect-panel bluetooth   Bluetooth panel (Super+B, or click the bar's Bluetooth icon)
connect-panel wifi --demo made-up networks and devices, to try the look
```

Run the same command again, press Esc or click outside to close it. Its
colours come from `~/.config/waybar/colors.css` (the theme writes it; the
path is set as `CONNECT_PANEL_COLOURS` in mango's `environment.conf`), so it
follows theme switches. Needs `python-gobject`, `gtk4`, `gtk4-layer-shell`,
NetworkManager and BlueZ (all in `packages/pacman.txt`). Earbud controls
(battery, noise control) only show with `budslink-git` from the AUR, which
isn't installed. Check it with `bash tests/connect-panel-test.sh`.
