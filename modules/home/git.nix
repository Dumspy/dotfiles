{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.myModules.home.git;
in {
  options.myModules.home.git = {
    enable = lib.mkEnableOption "git with signing and aliases";

    userName = lib.mkOption {
      type = lib.types.str;
      default = "Felix Berger";
      description = "Git user name";
    };

    userEmail = lib.mkOption {
      type = lib.types.str;
      default = "felix.enok.berger@gmail.com";
      description = "Git user email";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.gpg.enable = true;

    home.packages = [
      (pkgs.callPackage ../../packages/git-signing-key/package.nix {
        gnupg = config.programs.gpg.package;
        git = config.programs.git.package;
      })
    ];

    programs.git = {
      enable = true;

      ignores = [
        ".DS_Store"
      ];

      settings = {
        user = {
          name = cfg.userName;
          email = cfg.userEmail;
        };

        github.user = "dumspy";
        push.autoSetupRemote = true;
        core.editor = "nvim";
        init.defaultBranch = "development";

        alias = {
          dlog = "-c diff.external=difft log --ext-diff";
          dshow = "-c diff.external=difft show --ext-diff";
          ddiff = "-c diff.external=difft diff";
        };
      };
      signing = {
        format = "openpgp";
        # Each host has its own key, with the hostname in its UID
        # ("Name (host) <email>"), so look it up by email alone.
        key = "<${cfg.userEmail}>";
        signByDefault = true;
      };
    };
  };
}
