{
  lib,
  stdenvNoCC,
  fetchurl,
  kmod,
  linuxManualConfig,
  linuxPackages,
  sbsigntool,
  zstd,
}:

let
  # CachyOS deletes a release from its mirrors when the next one appears.
  version = "7.4.0";
  nvidiaVersion = "620.85.02";
  release = "${version}-6";
  modDirVersion = "${release}-cachyos-eac";
  repo = "https://us.cachyos.org/repo";
  fetchPackage =
    repoPath: name: hash:
    fetchurl {
      urls = [
        "${repo}/${repoPath}/${name}"
        "https://archive.cachyos.org/archive/${baseNameOf repoPath}/${name}"
      ];
      inherit hash;
    };
  fetchZen4 = fetchPackage "x86_64_v4/cachyos-znver4";
  fetchCommon = fetchPackage "x86_64/cachyos";
  kernelArchive = fetchZen4 "linux-cachyos-eac-${release}-x86_64.pkg.tar.zst" "sha256-tAAitPdBWiJI6Yxef98JGvW4qEbUTCd8Om0tTeoLiUs=";
  nvidiaArchive = fetchZen4 "linux-cachyos-eac-nvidia-open-${release}-x86_64.pkg.tar.zst" "sha256-+9LN3sC9R9edYJGsoawzaNwfeiWw5xWeT7IPSGAA7bE=";
  certificateArchive = fetchCommon "cachyos-eac-signing-key-1-2-any.pkg.tar.zst" "sha256-qnr47+0KwggYoPxCMiFQckI3arqzJJusQVJN3ztLxI0=";
  bootArchive = fetchCommon "systemd-boot-cachyos-signed-262.2_1-1-x86_64.pkg.tar.zst" "sha256-VVOov5qZydkkFEFOmRT7A1YIrr8AnDea8NNnJXqt/KY=";
  moduleTree = "usr/lib/modules/${modDirVersion}";
  kernelMetadata = linuxManualConfig {
    inherit version modDirVersion;
    src = kernelArchive;
    configfile = ./kernel.config;
    isZen = true;
  };
  kernel = lib.makeOverridable (
    {
      features ? { },
      kernelPatches ? [ ],
      randstructSeed ? "",
    }:
    assert lib.assertMsg (
      kernelPatches == [ ] && randstructSeed == ""
    ) "The vendor-signed CachyOS EAC kernel cannot be patched or rebuilt locally.";
    stdenvNoCC.mkDerivation {
      pname = "cachyos-eac-zen4";
      inherit version;

      outputs = [
        "out"
        "modules"
        "nvidia"
        "boot"
      ];

      nativeBuildInputs = [
        kmod
        sbsigntool
        zstd
      ];

      dontUnpack = true;
      dontBuild = true;
      # Stripping or patching the signed bytes invalidates the signatures.
      dontFixup = true;

      installPhase = ''
        runHook preInstall

        mkdir -p "$out" "$boot" "$modules/lib/modules" "$nvidia/lib/modules/${modDirVersion}"
        tar --zstd -xOf ${certificateArchive} usr/share/cachyos-eac/cachyos-eac-ca.crt > "$boot/cachyos-eac-ca.crt"
        tar --zstd -xOf ${bootArchive} usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed > "$boot/systemd-bootx64.efi"
        sbverify --cert "$boot/cachyos-eac-ca.crt" "$boot/systemd-bootx64.efi"

        tar --zstd -xf ${kernelArchive} "${moduleTree}"
        sbverify --cert "$boot/cachyos-eac-ca.crt" "${moduleTree}/vmlinuz"
        mv "${moduleTree}/vmlinuz" "$out/bzImage"
        mv "${moduleTree}" "$modules/lib/modules/"
        # The vendor signs these modules. This marker is consumed by aggregateModules.
        touch "$modules/lib/modules/${modDirVersion}/modules.cer"
        depmod -b "$modules" "${modDirVersion}"

        tar --zstd -xf ${nvidiaArchive} "${moduleTree}/extramodules"
        for module in "${moduleTree}"/extramodules/*.ko.zst; do
          zstd -dc "$module" > check.ko
          read -r release _ < <(modinfo -F vermagic check.ko)
          test "$release" = "${modDirVersion}"
          test "$(modinfo -F version check.ko)" = "${nvidiaVersion}"
          test "$(tail -c 28 check.ko)" = '~Module signature appended~'
          touch "''${module%.zst}.cer"
        done
        mv "${moduleTree}/extramodules" "$nvidia/lib/modules/${modDirVersion}/"

        runHook postInstall
      '';

      passthru = {
        inherit kernelPatches modDirVersion nvidiaVersion;
        inherit (kernelMetadata)
          baseVersion
          buildDTBs
          config
          configfile
          isZen
          kernelAtLeast
          kernelOlder
          stdenv
          target
          ;
        features = {
          efiBootStub = kernelMetadata.config.isYes "EFI_STUB";
          ia32Emulation = kernelMetadata.config.isYes "IA32_EMULATION";
          netfilterRPFilter = kernelMetadata.config.isEnabled "IP_NF_MATCH_RPFILTER";
        }
        // features;
      };

      meta = {
        description = "CachyOS-signed Easy Anti-Cheat Linux kernel for AMD Zen 4";
        homepage = "https://github.com/CachyOS/linux-cachyos";
        license = with lib.licenses; [
          gpl2Only
          lgpl21Plus
          mit
        ];
        platforms = [ "x86_64-linux" ];
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      };
    }
  ) { };
  nvidiaUserspace = linuxPackages.nvidiaPackages.mkDriver {
    version = kernel.nvidiaVersion;
    sha256_64bit = "sha256-fk2KHmkMo9S5vVZQ0ZRQuGTvlw600Kizp038uEOV5TQ=";
    openSha256 = "sha256-pMAfJikevW482raBJdRBfqMwP9tJemA2znTVJRumPCo=";
    settingsSha256 = "sha256-FNI2CPrH4Bwde4lHH4jiR8veuZLkz9mzJqnYfRRkMws=";
    persistencedSha256 = "sha256-VpnStvOPKS7teaUY3enObBuDSaS4F1p71ZyXBV8T8as=";
  };
in
kernel
// {
  kernelPackages = lib.makeExtensible (_: {
    inherit kernel;
    inherit (kernel) kernelAtLeast kernelOlder stdenv;

    # The vendor-signed NVIDIA module and userspace must share one release.
    nvidiaPackages.production = nvidiaUserspace.overrideAttrs (old: {
      passthru = old.passthru // {
        open = kernel.nvidia;
      };
    });
  });
}
