# LLVM 19.1.7, AArch64 back end only, static libraries for llvmpipe -> /work/llvm-build (llvm-config is a static binary that runs here).
. /w/scripts/a64/gfx/env.sh
[ -d /work/llvm-project-19.1.7.src ] || tar -C /work -xf /o/dl/llvm-project-19.1.7.src.tar.xz --exclude='*/test/*' --exclude='*/unittests/*'
B=/work/llvm-build
[ -f $B/build.ninja ] || cmake -G Ninja -S /work/llvm-project-19.1.7.src/llvm -B $B -DCMAKE_BUILD_TYPE=MinSizeRel \
  -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=aarch64 -DCMAKE_C_COMPILER=$T/bin/cc -DCMAKE_CXX_COMPILER=$T/bin/c++ \
  -DCMAKE_EXE_LINKER_FLAGS=-static -DLLVM_HOST_TRIPLE=aarch64-linux-android -DLLVM_DEFAULT_TARGET_TRIPLE=aarch64-linux-android \
  -DLLVM_TARGETS_TO_BUILD=AArch64 -DLLVM_TARGET_ARCH=AArch64 -DLLVM_NATIVE_TOOL_DIR=/usr/lib/llvm-19/bin \
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF -DLLVM_INCLUDE_UTILS=OFF \
  -DLLVM_ENABLE_TERMINFO=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_LIBEDIT=OFF \
  -DLLVM_ENABLE_PIC=ON -DLLVM_BUILD_TOOLS=OFF
ninja -C $B -j$J llvm-config LLVMMCJIT LLVMOrcJIT LLVMExecutionEngine LLVMBitWriter LLVMScalarOpts LLVMInstCombine LLVMTransformUtils \
  LLVMCoroutines LLVMipo LLVMPasses LLVMMCDisassembler LLVMAArch64CodeGen LLVMAArch64AsmParser LLVMAArch64Desc LLVMAArch64Info LLVMAArch64Disassembler LLVMInterpreter LLVMExtensions LLVMLTO
du -sh $B; $B/bin/llvm-config --version
