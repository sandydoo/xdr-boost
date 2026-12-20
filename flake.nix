{
  description = "Headless macOS XDR brightness booster with Control Center controls and widgets";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      darwinSystems = [ "aarch64-darwin" ];
      forDarwin = f: nixpkgs.lib.genAttrs darwinSystems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forDarwin (pkgs: rec {
        xdr-boost = pkgs.callPackage ./nix/package.nix { };
        default = xdr-boost;
      });

      overlays.default = final: _prev: {
        xdr-boost = final.callPackage ./nix/package.nix { };
      };

      darwinModules = rec {
        xdr-boost = import ./nix/darwin-module.nix { inherit self; };
        default = xdr-boost;
      };

      devShells = forDarwin (pkgs: {
        # mkShellNoCC avoids overriding DEVELOPER_DIR/SDKROOT so xcodebuild finds Xcode.
        default = pkgs.mkShellNoCC {
          packages = with pkgs; [
            xcodegen
            nixfmt
          ];
        };
      });

      formatter = forDarwin (pkgs: pkgs.nixfmt);
    };
}
