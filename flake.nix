{
  description = "Toucan ZMK config: reproducible build toolchain + editor tooling";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAllSystems (
        pkgs:
        let
          # Zephyr 3.5 (ZMK v0.3) build deps. Python pinned below 3.14 because
          # Zephyr 3.5's scripts predate it.
          pyEnv = (
            (pkgs.python312.override {
              # pykwalify's test suite fails in nixpkgs (testfixtures missing
              # typing_extensions); the library itself is fine.
              packageOverrides = _: prev: {
                pykwalify = prev.pykwalify.overridePythonAttrs { doCheck = false; };
              };
            }).withPackages (
              ps: with ps; [
                ps.west # explicit: the `west` launcher below would shadow `with ps;`
                pyelftools
                pyyaml
                pykwalify
                packaging
                # ZMK Studio RPC (nanopb codegen)
                protobuf
                grpcio-tools
                # ZMK v0.3's nanopb imports pkg_resources, which setuptools
                # >= 81 no longer ships. It only calls resource_filename(), so
                # shim that instead of pinning an old setuptools (which would
                # rebuild every Python package).
                (toPythonModule (
                  pkgs.writeTextDir "${python.sitePackages}/pkg_resources/__init__.py" ''
                    import importlib, os

                    def resource_filename(package, resource):
                        mod = importlib.import_module(package)
                        return os.path.join(os.path.dirname(mod.__file__), resource)
                  ''
                ))
              ]
            )
          );

          # nixpkgs' wrapped `west` prepends the *bare* python3.12 to PATH, so
          # everything it spawns (cmake -> ninja -> nanopb's `#!/usr/bin/env
          # python3` scripts) loses pyEnv's packages. Run it from pyEnv instead.
          west = pkgs.writeShellScriptBin "west" ''exec ${pyEnv}/bin/python -m west "$@"'';
        in
        {
          default = pkgs.mkShellNoCC {
            packages = with pkgs; [
            west # must precede pyEnv so it shadows pyEnv's bin/west
            pyEnv
            cmake
            ninja
            dtc
            gcc-arm-embedded
            protobuf

            # Editor tooling
            dts-lsp
            clang-tools # clangd + clang-format (style: .clang-format, copied from ZMK)
            just
            tio # serial console for USB logging builds (`just log`)
          ];

          # Use the nixpkgs arm toolchain instead of downloading the Zephyr SDK.
          ZEPHYR_TOOLCHAIN_VARIANT = "gnuarmemb";
          GNUARMEMB_TOOLCHAIN_PATH = "${pkgs.gcc-arm-embedded}";
          };
        }
      );
    };
}
