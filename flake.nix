{
  description = "Dev Dashboard - Rails app for tracking work items";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # Pin nixpkgs for playwright-driver to match playwright-ruby-client gem (1.58.x)
    nixpkgs-playwright.url = "github:NixOS/nixpkgs/9cded172058da9dfa6b3227d46ff30ea2023698a";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, nixpkgs-playwright, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        pkgs-pw = nixpkgs-playwright.legacyPackages.${system};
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
            pkgs.flyctl
            pkgs-pw.playwright-driver
          ];

          shellHook = ''
            export GEM_HOME="$PWD/.gems"
            export PATH="$GEM_HOME/bin:$PATH"
            export BUNDLE_PATH="$GEM_HOME"
            export PLAYWRIGHT_BROWSERS_PATH="${pkgs-pw.playwright-driver.browsers}"
            export PLAYWRIGHT_CLI_EXECUTABLE_PATH="node ${pkgs-pw.playwright-driver}/cli.js"
            export TAILWINDCSS_INSTALL_DIR="${pkgs.tailwindcss_4}/bin"

            # Bridge Nix browser versions for playwright-ruby-client compatibility
            if [ -x "$PWD/script/setup-playwright-browsers" ]; then
              export PLAYWRIGHT_BROWSERS_PATH=$("$PWD/script/setup-playwright-browsers")
            fi
          '';
        };
      });
}
