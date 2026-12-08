# System-wide direnv shell hook (bash and zsh).
# Sourced from /etc/profile.d by /etc/profile, /etc/bashrc, and /etc/zshrc,
# so both login and interactive shells are covered. Fish uses
# /usr/share/fish/vendor_conf.d/direnv.fish instead.
case $- in
*i*)
    if command -v direnv >/dev/null 2>&1; then
        if [ -n "${BASH_VERSION:-}" ]; then
            eval "$(direnv hook bash)"
        elif [ -n "${ZSH_VERSION:-}" ]; then
            eval "$(direnv hook zsh)"
        fi
    fi
    ;;
esac
