# Builder for Mesa, LLVM, libdrm and VROOOM for the arm64 guest: native arm64 clang 19 (no Rosetta) with the NDK's sysroot.
# The NDK parts (r29, clang 21: sysroot with static libc++, compiler-rt builtins) come out of the local image jbr-spdf-ndk,
# which downloaded them from dl.google.com; API 22 stubs match bionic 5.1. docs/spikes/A64-mesa.md.
FROM --platform=linux/amd64 jbr-spdf-ndk AS ndk
FROM --platform=linux/arm64 debian:trixie-slim
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      clang-19 lld-19 llvm-19 llvm-19-dev libclang-19-dev libclang-cpp19-dev libclc-19 libclc-19-dev llvm-spirv-19 libllvmspirvlib-19-dev \
      spirv-tools glslang-tools meson ninja-build cmake pkg-config flex bison python3 python3-mako python3-yaml python3-packaging \
      g++ libdrm-dev zlib1g-dev libexpat1-dev libelf-dev libzstd-dev xz-utils patch git curl ca-certificates file cpio >/dev/null \
    && rm -rf /var/lib/apt/lists/*
COPY --from=ndk /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot /opt/ndk/sysroot
COPY --from=ndk /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/lib/clang/21/lib/linux /opt/ndk/rt
