# Dotfiles

My desktop configs (MangoWC), kept like David's: every app has a folder in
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
