{
  description = "Dev Dashboard - Rails app for tracking work items";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        ruby = pkgs.ruby_3_3;
      in
      {
        devShells.default = pkgs.mkShell {
          buildInputs = [
            ruby
            pkgs.sqlite
            pkgs.libyaml
            pkgs.pkg-config
            pkgs.gcc
            pkgs.gnumake
            pkgs.zlib
            pkgs.nodejs
            pkgs.tailwindcss_4
            pkgs.playwright-driver
          ];

          shellHook = ''
            export GEM_HOME="$PWD/.gems"
            export PATH="$GEM_HOME/bin:$PATH"
            export BUNDLE_PATH="$GEM_HOME"
            export PLAYWRIGHT_BROWSERS_PATH="${pkgs.playwright-driver.browsers}"
            export TAILWINDCSS_INSTALL_DIR="${pkgs.tailwindcss_4}/bin"

            # Bridge Nix browser versions for playwright-ruby-client compatibility
            if [ -x "$PWD/script/setup-playwright-browsers" ]; then
              export PLAYWRIGHT_BROWSERS_PATH=$("$PWD/script/setup-playwright-browsers")
            fi
          '';
        };
      });
}
