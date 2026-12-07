{
  writeShellApplication,
  coreutils,
  gawk,
  git,
  gnupg,
  gnused,
  hostname,
}:
writeShellApplication {
  name = "git-signing-key";
  runtimeInputs = [coreutils gawk git gnupg gnused hostname];
  # Only the tools above are on PATH, so a missing dependency fails the build
  # instead of the first run.
  inheritPath = false;
  text = builtins.readFile ./git-signing-key.sh;
}
