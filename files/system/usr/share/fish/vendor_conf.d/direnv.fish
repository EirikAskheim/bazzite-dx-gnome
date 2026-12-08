# System-wide direnv hook for fish.
if status is-interactive; and command -q direnv
    direnv hook fish | source
end
