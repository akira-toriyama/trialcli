{
  # go-template — `nix run github:akira-toriyama/go-template` or `nix develop`.
  #
  # version stays "dev": a build from source has no release number, and the
  # commit comes from the flake's own git rev.
  #
  # vendorHash is null because the module has no dependencies, so there is no
  # go.sum and nothing to vendor.
  description = "A command-line tool that does nothing yet";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs { inherit system; };
        version = "dev";
        rev = self.rev or self.dirtyRev or "unknown";
        v = "github.com/akira-toriyama/go-template/internal/version";
      in
      {
        packages.default = pkgs.buildGoModule {
          pname = "go-template";
          inherit version;
          src = ./.;
          vendorHash = null;
          ldflags = [
            "-s" "-w"
            "-X ${v}.Version=${version}"
            "-X ${v}.Commit=${rev}"
          ];
          subPackages = [ "cmd/go-template" ];
          meta = with pkgs.lib; {
            description = "A command-line tool that does nothing yet";
            homepage = "https://github.com/akira-toriyama/go-template";
            license = licenses.mit;
            mainProgram = "go-template";
          };
        };

        apps.default = flake-utils.lib.mkApp {
          drv = self.packages.${system}.default;
          name = "go-template";
        };

        devShells.default = pkgs.mkShell {
          # pkgs.go, not a pinned go_1_xx: nixpkgs removes EOL versions. go
          # switches up to go.mod's `toolchain` when that is newer.
          packages = [ pkgs.go pkgs.golangci-lint pkgs.govulncheck ];
        };
      });
}
