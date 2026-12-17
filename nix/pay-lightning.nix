{
  lib,
  rustPlatform,
  cmake,
  perl,
  pkg-config,
  protobuf,
  lnPaymentsSrc,
}:

# The Lightning payments plugin (pay-lightning). The host starts it from a
# [[plugin]] entry whose command is this package's binary.
rustPlatform.buildRustPackage {
  pname = "pay-lightning";
  version =
    (builtins.fromTOML (builtins.readFile "${lnPaymentsSrc}/Cargo.toml")).workspace.package.version;

  src = lnPaymentsSrc;

  cargoLock = {
    lockFile = "${lnPaymentsSrc}/Cargo.lock";
    allowBuiltinFetchGit = true;
  };

  nativeBuildInputs = [
    cmake # aws-lc-sys
    perl
    pkg-config
  ];
  dontUseCmakeConfigure = true;

  env.PROTOC = lib.getExe' protobuf "protoc";

  # Older pinned mesh-llm-plugin revisions call protoc_bin_vendored directly
  # without checking PROTOC first; patch any such vendored build scripts.
  postPatch = ''
    for buildScript in $(grep -l protoc_bin_vendored "$cargoDepsCopy"/*/build.rs || true); do
      if ! grep -q 'var_os("PROTOC")' "$buildScript"; then
        substituteInPlace "$buildScript" \
          --replace-fail 'protoc_bin_vendored::protoc_bin_path().expect("vendored protoc")' \
            'std::path::PathBuf::from("${lib.getExe' protobuf "protoc"}")'
      fi
    done
  '';

  cargoBuildFlags = [
    "-p"
    "mesh-llm-pay-lightning"
    "--bin"
    "pay-lightning"
  ];
  doCheck = false;

  meta = {
    description = "Lightning payments plugin for MeshLLM";
    homepage = "https://github.com/Mesh-LLM/ln-payments-plugin";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "pay-lightning";
  };
}
