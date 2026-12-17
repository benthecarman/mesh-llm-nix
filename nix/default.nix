{
  lib,
  newScope,
  config,
  src,
  skippySrc ? null,
  rev ? null,
  uiPnpmDepsHash ? null,
  nwcWalletSrc,
  lnPaymentsSrc,
  ldkServerWalletSrc,
  openaiEndpointSrc,
}:

lib.makeScope newScope (
  self:
  let
    workspace = builtins.fromTOML (builtins.readFile "${src}/Cargo.toml");
    cargoLock = builtins.fromTOML (builtins.readFile "${src}/Cargo.lock");
    uiLock = "${src}/mesh/crates/mesh-llm-ui/pnpm-lock.yaml";
    uiLockSha256 = builtins.hashFile "sha256" uiLock;
    knownUiHashes = lib.importJSON ./ui-pnpm-deps.json;

    # Resolve the matching Mesh-LLM/skippy revision from Cargo.lock (when
    # mesh-llm tracks Skippy via git) or scripts/skippy-pin.sh (for crates.io
    # releases).
    skippyFfiPkg = lib.findFirst (p: p.name == "skippy-ffi") null cargoLock.package;
    skippyLockMatch =
      if skippyFfiPkg != null && skippyFfiPkg ? source then
        builtins.match "git\\+https://github\\.com/Mesh-LLM/skippy[^#]*#([0-9a-f]{40})" skippyFfiPkg.source
      else
        null;
    skippyPinScript =
      if builtins.pathExists "${src}/scripts/skippy-pin.sh" then
        builtins.readFile "${src}/scripts/skippy-pin.sh"
      else
        "";
    skippyScriptMatch = builtins.match ".*pin_rev=\"([0-9a-f]{40})\".*" skippyPinScript;
    resolvedSkippyRev =
      if skippyLockMatch != null then
        builtins.head skippyLockMatch
      else if skippyScriptMatch != null then
        builtins.head skippyScriptMatch
      else
        throw "mesh-llm-nix: could not determine Skippy revision from Cargo.lock or scripts/skippy-pin.sh";
  in
  {
    meshLlmSrc = src;
    skippySrc =
      if skippySrc != null then
        skippySrc
      else
        builtins.fetchGit {
          url = "https://github.com/Mesh-LLM/skippy";
          rev = resolvedSkippyRev;
          shallow = true;
        };
    skippyVersion =
      (builtins.fromTOML (builtins.readFile "${self.skippySrc}/Cargo.toml")).workspace.package.version;
    meshLlmRev = rev;
    meshLlmVersion = workspace.workspace.package.version;
    # The version the host reports. Builds from a commit carry its short SHA,
    # like upstream's non-release builds, so they are not mistaken for a
    # published release.
    meshLlmBuildVersion =
      if rev == null then
        self.meshLlmVersion
      else
        "${self.meshLlmVersion}+g${lib.toUpper (builtins.substring 0 6 rev)}";

    # pnpm dependency hashes are keyed by the lock file, so a new source pin
    # with an unchanged console lock needs no new hash.
    uiPnpmDepsHash =
      if uiPnpmDepsHash != null then
        uiPnpmDepsHash
      else
        knownUiHashes.${uiLockSha256} or (lib.warn ''
          mesh-llm-nix: no pnpm dependency hash is known for this console lock
          file (pnpm-lock.yaml sha256 ${uiLockSha256}). The build will fail and
          print the correct hash. Pass it as uiPnpmDepsHash, or add it to
          nix/ui-pnpm-deps.json.
        '' lib.fakeHash);

    llamaCppPin = lib.trim (builtins.readFile "${self.skippySrc}/llama_cpp/upstream.txt");
    llamaCppUpstream = builtins.fetchGit {
      url = "https://github.com/ggml-org/llama.cpp";
      rev = self.llamaCppPin;
      shallow = true;
    };

    llama-cpp-skippy = self.callPackage ./llama-cpp-skippy.nix { };
    mesh-llm-ui = self.callPackage ./mesh-llm-ui.nix { };
    mesh-llm-unwrapped = self.callPackage ./mesh-llm-unwrapped.nix { };
    skippy-unwrapped = self.callPackage ./skippy-unwrapped.nix { };

    native-runtime-cpu = self.callPackage ./native-runtime.nix { backend = "cpu"; };
    native-runtime-vulkan = self.callPackage ./native-runtime.nix { backend = "vulkan"; };
    native-runtime-cuda = self.callPackage ./native-runtime.nix { backend = "cuda"; };

    mesh-llm = self.callPackage ./product.nix { nativeRuntime = self.native-runtime-cpu; };
    mesh-llm-vulkan = self.callPackage ./product.nix {
      pname = "mesh-llm-vulkan";
      nativeRuntime = self.native-runtime-vulkan;
    };
    mesh-llm-cuda = self.callPackage ./product.nix {
      pname = "mesh-llm-cuda";
      nativeRuntime = self.native-runtime-cuda;
    };
    # The variant matching the package set's configuration.
    mesh-llm-default = if config.cudaSupport or false then self.mesh-llm-cuda else self.mesh-llm;

    inherit nwcWalletSrc;
    nwc-wallet = self.callPackage ./nwc-wallet.nix { };

    inherit lnPaymentsSrc;
    pay-lightning = self.callPackage ./pay-lightning.nix { };

    inherit ldkServerWalletSrc;
    ldk-server-wallet = self.callPackage ./ldk-server-wallet.nix { };

    inherit openaiEndpointSrc;
    openai-endpoint = self.callPackage ./openai-endpoint.nix { };

    skippy = self.callPackage ./product.nix {
      pname = "skippy";
      binPkg = self.skippy-unwrapped;
      version = self.skippyVersion;
      programs = [ "skippy" ];
      nativeRuntime = self.native-runtime-cpu;
    };
  }
)
