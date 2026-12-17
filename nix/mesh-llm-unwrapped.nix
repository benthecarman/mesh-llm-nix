{
  lib,
  rustPlatform,
  cmake,
  openssl,
  perl,
  pkg-config,
  protobuf,
  meshLlmSrc,
  meshLlmVersion,
  meshLlmBuildVersion,
  mesh-llm-ui,
}:

# The backend-neutral MeshLLM host. It does not link llama.cpp; it loads a
# packaged Skippy native runtime bundle at startup.
rustPlatform.buildRustPackage {
  pname = "mesh-llm-unwrapped";
  version = meshLlmVersion;

  src = meshLlmSrc;

  # Dependencies follow the source's own lock file (including the Skippy git
  # revision when tracking main), so new source pins need no hash update here.
  cargoLock = {
    lockFile = "${meshLlmSrc}/Cargo.lock";
    allowBuiltinFetchGit = true;
  };

  nativeBuildInputs = [
    cmake # aws-lc-sys
    perl
    pkg-config
  ];
  buildInputs = [ openssl ];
  dontUseCmakeConfigure = true;

  postPatch = ''
    # The repository config adds an sccache wrapper and linker probes that
    # do not apply inside the Nix sandbox.
    rm -f .cargo/config.toml

    cp -r ${mesh-llm-ui} mesh/crates/mesh-llm-ui/dist
  '';

  env = {
    MESH_LLM_BUILD_VERSION = meshLlmBuildVersion;
    PROTOC = lib.getExe' protobuf "protoc";
  };

  # Distribution build: embed the web UI and load the dynamic native runtime;
  # leave onnx-task-runtime off so ort-sys never tries to download binaries.
  cargoBuildFlags = [
    "-p"
    "mesh-llm"
    "--bin"
    "mesh-llm"
    "--no-default-features"
    "--features"
    "web-ui,dynamic-native-runtime"
  ];

  # The workspace test suites need models, networking, and native runtimes.
  doCheck = false;

  meta = {
    description = "MeshLLM host without a bundled native runtime";
    homepage = "https://github.com/Mesh-LLM/mesh-llm";
    license = lib.licenses.mit;
    mainProgram = "mesh-llm";
  };
}
