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

```
sudo pacman -S --needed git stow github-cli fzf
gh auth login && gh auth setup-git
git clone https://github.com/sami-punhing/dotfiles ~/dotfiles
~/dotfiles/home/bin/.local/bin/dots link
```

## Themes

Four fixed colour themes: Monochrome, Gruvbox (dark), Catppuccin (Mocha) and
Everforest (dark). Super+T opens the picker, or from a terminal:

```
theme                 list the themes (the active one is marked)
theme everforest      switch (also: monochrome, gruvbox, catppuccin)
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
