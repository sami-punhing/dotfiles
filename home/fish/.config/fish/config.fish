
# Disable Fish's default welcome greeting.
set -g fish_greeting

if status is-interactive
    # Commands to run in interactive sessions can go here
end

if status is-interactive
    zoxide init fish | source
    starship init fish | source
end

if status is-interactive
    zoxide init fish | source
    starship init fish | source
end


alias s="paru -S"
alias ss="paru -Ss"
alias c="clear"
alias r="paru -R"
alias f="fastfetch"
alias b="btop"
alias m="rmpc"

# Created by `pipx` on 2026-11-28 21:31:18
set PATH $PATH /home/punhing/.local/bin

# opencode
fish_add_path /home/punhing/.opencode/bin
