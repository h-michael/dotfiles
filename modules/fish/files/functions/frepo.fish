function frepo -d "cd to selected git repository"
    set -l dir (ghq list --full-path | fzf +m --delimiter=/ --with-nth=4.. --prompt="Select repository: ")
    if test -n "$dir"
        cd $dir
    end
end
