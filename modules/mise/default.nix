{
  pkgs,
  ...
}:

{
  programs.mise = {
    enable = true;
    package = pkgs.unstable.mise;
    enableFishIntegration = false;

    globalConfig = {
      # Tools shared by every host. Platform-specific tools are added in
      # home/darwin.nix and home/linux.nix; globalConfig merges them in.
      tools = {
        # Runtime versions (keep for project-specific version management)
        node = "26.14.0";
        zig = "latest";

        # Tools not yet in Nix or need mise management
        # Prebuilt binary; cargo:cargo-nextest would compile from source
        "aqua:nextest-rs/nextest/cargo-nextest" = "latest";

        # LLM Tools (npm packages, keep in mise)
        # copilot-language-server moved to nixpkgs (see home/common.nix) —
        # mise's npm backend can't install it, see comment there.
        "npm:@zed-industries/claude-code-acp" = "latest";
        "npm:@openai/codex" = "latest";
        "npm:@github/copilot" = "latest";

        # Language Servers not in nixpkgs or need special handling
        "npm:tombi" = "latest";
      };

      settings = {
        experimental = true;
        lockfile = true;
        # Exclude shell-script plugin backends (arbitrary code execution risk).
        disable_backends = [
          "asdf"
          "vfox"
        ];
        idiomatic_version_file_enable_tools = [
          "node"
          "terraform"
        ];
        # Mitigate supply chain attacks by only allowing tool versions
        # released at least 3 days ago. npm lets authors unpublish within
        # 72 hours, so a broken or compromised release is usually gone by
        # then.
        minimum_release_age = "3d";

        all_compile = false;

        # Supply chain hardening: enable extra-secure behaviour and signature
        # / attestation verification across backends.
        paranoid = true;
        slsa = true;
        github_attestations = true;
        gpg_verify = true;
        prereleases = false;
      };
    };
  };
}
