# LLVM 19.1.7, the target CPU's back end only, static libraries for llvmpipe -> /work/llvm-build (llvm-config is a static binary that runs here).
. /w/scripts/a64/gfx/env.sh
[ -d /work/llvm-project-19.1.7.src ] || tar -C /work -xf /o/dl/llvm-project-19.1.7.src.tar.xz --exclude='*/test/*' --exclude='*/unittests/*'
B=/work/llvm-build$S
# x86_64: radeonsi compiles AMD shaders with LLVM
TG=$LL; AMD=; [ -z "$S" ] || { TG="X86;AMDGPU"; AMD="LLVMAMDGPUCodeGen LLVMAMDGPUAsmParser LLVMAMDGPUDesc LLVMAMDGPUInfo LLVMAMDGPUDisassembler"
  [ ! -f $B/build.ninja ] || cmake -S /work/llvm-project-19.1.7.src/llvm -B $B -DLLVM_TARGETS_TO_BUILD="$TG" >/dev/null; }
[ -f $B/build.ninja ] || cmake -G Ninja -S /work/llvm-project-19.1.7.src/llvm -B $B -DCMAKE_BUILD_TYPE=MinSizeRel \
  -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=$CPU -DCMAKE_C_COMPILER=$T/bin/cc -DCMAKE_CXX_COMPILER=$T/bin/c++ \
  -DCMAKE_EXE_LINKER_FLAGS=-static -DLLVM_HOST_TRIPLE=$CPU-linux-android -DLLVM_DEFAULT_TARGET_TRIPLE=$CPU-linux-android \
  -DLLVM_TARGETS_TO_BUILD="$TG" -DLLVM_TARGET_ARCH=$LL -DLLVM_NATIVE_TOOL_DIR=/usr/lib/llvm-19/bin \
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF -DLLVM_INCLUDE_UTILS=OFF \
  -DLLVM_ENABLE_TERMINFO=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_LIBEDIT=OFF \
  -DLLVM_ENABLE_PIC=ON -DLLVM_BUILD_TOOLS=OFF
ninja -C $B -j$J llvm-config LLVMMCJIT LLVMOrcJIT LLVMExecutionEngine LLVMBitWriter LLVMScalarOpts LLVMInstCombine LLVMTransformUtils \
  $([ $LL != X86 ] || echo LLVMMCA LLVMX86TargetMCA) LLVMCoroutines LLVMipo LLVMPasses LLVMMCDisassembler LLVM${LL}CodeGen LLVM${LL}AsmParser LLVM${LL}Desc LLVM${LL}Info LLVM${LL}Disassembler LLVMInterpreter LLVMExtensions LLVMLTO $AMD
du -sh $B; $B/bin/llvm-config --version
