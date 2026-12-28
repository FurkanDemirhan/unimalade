FROM debian:trixie-slim
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends device-tree-compiler python3 cpio gzip xz-utils dosfstools mtools e2fsprogs gcc libc6-dev make git ca-certificates flex bison bc libfdt-dev >/dev/null
