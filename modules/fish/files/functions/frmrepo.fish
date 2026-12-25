function frmrepo -d "Remove selected git repositories after confirmation"
    set -l repos (ghq list --full-path | fzf --multi --prompt="Select repositories to remove: ")

    if test -z "$repos"
        return 0
    end

    echo "Selected repositories for removal:"
    for repo in $repos
        # Work that exists only in this clone
        set -l local_only
        set -l changed (git -C $repo status --porcelain 2>/dev/null | count)
        set -l unpushed (git -C $repo log --oneline HEAD --branches --not --remotes 2>/dev/null | count)
        set -l stashed (git -C $repo stash list 2>/dev/null | count)
        set -l worktrees (git -C $repo worktree list 2>/dev/null | count)
        test $changed -gt 0; and set -a local_only "$changed uncommitted"
        test $unpushed -gt 0; and set -a local_only "$unpushed unpushed"
        test $stashed -gt 0; and set -a local_only "$stashed stashed"
        test $worktrees -gt 1; and set -a local_only (math $worktrees - 1)" linked worktree(s)"

        if test -n "$local_only"
            echo "  - $repo "(set_color yellow)"["(string join ", " $local_only)"]"(set_color normal)
        else
            echo "  - $repo"
        end
    end
    echo ""

    read -l -P "Remove these directories? [y/N] " confirm
    if test "$confirm" = y -o "$confirm" = Y
        rm -rf -- $repos
    else
        echo Cancelled
    end
end
