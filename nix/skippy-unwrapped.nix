{
  lib,
  rustPlatform,
  cmake,
  onnxruntime,
  openssl,
  perl,
  pkg-config,
  protobuf,
  skippySrc,
  skippyVersion,
}:

# The standalone Skippy server without a bundled native runtime.
rustPlatform.buildRustPackage {
  pname = "skippy-unwrapped";
  version = skippyVersion;

  src = skippySrc;

  cargoLock = {
    lockFile = "${skippySrc}/Cargo.lock";
    allowBuiltinFetchGit = true;
  };

  nativeBuildInputs = [
    cmake # aws-lc-sys
    perl
    pkg-config
  ];
  buildInputs = [
    onnxruntime
    openssl
  ];
  dontUseCmakeConfigure = true;

  postPatch = ''
    rm -f .cargo/config.toml
  '';

  env = {
    PROTOC = lib.getExe' protobuf "protoc";
    ORT_STRATEGY = "system";
    ORT_LIB_LOCATION = "${onnxruntime}/lib";
    ORT_PREFER_DYNAMIC_LINK = "1";
    ORT_SKIP_DOWNLOAD = "1";
  };

  cargoBuildFlags = [
    "-p"
    "skippy-cli"
    "--bin"
    "skippy"
    "--features"
    "dynamic-native-runtime"
  ];

  doCheck = false;

  meta = {
    description = "Standalone Skippy inference server without a bundled native runtime";
    homepage = "https://github.com/Mesh-LLM/skippy";
    license = lib.licenses.mit;
    mainProgram = "skippy";
  };
}
