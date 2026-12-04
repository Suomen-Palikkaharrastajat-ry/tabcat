# Nix-managed frontend tools, built from the locked package manifest below.
{ pkgs }:
import ../vendor/master-builder/pkgs/mk-npm-tools.nix {
  inherit pkgs;
  name = "tabcat";
  src = ./.;
  hash = "sha256-9ulFaZD0Wfq9/5SMc/UbcXRrPwighBK2q5LyA6Qq8Tk=";
}
