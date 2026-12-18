{
  config,
  pkgs,
  lib,
  ...
}:

{
  # Unwrapped Neovim from nixpkgs-unstable. The wrapper only adds PATH
  # entries and provider flags, which this configuration already covers:
  # the tools are in home.packages and the providers are disabled in
  # init.lua. Plugins are lazy.nvim's, so home-manager installs the
  # binary and places the configuration below.
  home.packages = [ pkgs.unstable.neovim-unwrapped ];

  xdg.configFile."nvim" = {
    source = ./files;
    recursive = true;
  };

  # lazy.nvim rewrites its lockfile on install/update, so link it to the
  # git checkout instead of the read-only store; updates then show up as
  # diffs to review and commit. Assumes the checkout lives at the ghq path.
  xdg.configFile."nvim/lazy-lock.json".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/ghq/github.com/h-michael/dotfiles/modules/nvim/lazy-lock.json";
}
