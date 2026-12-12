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
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = with pkgs; [
            # Zephyr 3.5 (ZMK v0.3) build deps. Python pinned below 3.14 because
            # Zephyr 3.5's scripts predate it.
            ((python312.override {
              # pykwalify's test suite fails in nixpkgs (testfixtures missing
              # typing_extensions); the library itself is fine.
              packageOverrides = _: prev: {
                pykwalify = prev.pykwalify.overridePythonAttrs { doCheck = false; };
              };
            }).withPackages (
              ps: with ps; [
                west
                pyelftools
                pyyaml
                pykwalify
                packaging
                # ZMK Studio RPC (nanopb codegen)
                protobuf
                grpcio-tools
              ]
            ))
            cmake
            ninja
            dtc
            gcc-arm-embedded
            protobuf

            # Editor tooling
            dts-lsp
            just
          ];

          # Use the nixpkgs arm toolchain instead of downloading the Zephyr SDK.
          ZEPHYR_TOOLCHAIN_VARIANT = "gnuarmemb";
          GNUARMEMB_TOOLCHAIN_PATH = "${pkgs.gcc-arm-embedded}";
        };
      });
    };
}
