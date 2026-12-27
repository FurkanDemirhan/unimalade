# Sourced by the host scripts: ARCH=arm64 (default) or x86_64. x86_64 uses directory x64/ of volume jbr-a64 as /work (own
# trees of the same names) and artifacts/scratch/x64; D = that directory name. docs/spikes/X64-port.md.
ARCH=${ARCH:-arm64}
case $ARCH in
  arm64) D=a64 ;;
  x86_64) D=x64; A64_SUB=${A64_SUB:-x64}; docker run --rm --name jbr-x64-mkdir$$ --network none -v jbr-a64:/v alpine mkdir -p /v/$A64_SUB || exit 1 ;;
  *) echo "ARCH=arm64|x86_64"; exit 2 ;;
esac
