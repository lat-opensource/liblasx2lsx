#!/bin/sh
# SPDX-License-Identifier: MIT
#
# Fetch the loongnix gcc8 cross toolchain used to build the OLD world
# (OBJABI_V0, deb arch "loongarch64") from amd64 Linux. The tarball is
# x86_64-hosted only, which is why LoongArch hosts cannot cross-build
# the old world at all.
#
# Usage: fetch_gcc8.sh <dest-dir>
# Env:   GCC8_URL  (default https://ftp.loongnix.cn/toolchain/gcc/release/loongarch/gcc8)
#        GCC8_PKG  (default loongson-gnu-toolchain-8.3-x86_64-loongarch64-linux-gnu-rc1.6.tar.xz)
# Exit:  0 ok, non-zero on any failure (never falls back silently).
set -u

# ==== BEGIN fn=fetch_url ====
# fetch_url <url> <out> [tries] —— 默认 5 次。ftp.loongnix.cn 偶发传输中断（curl 18），
# 必须用 --retry-all-errors 才能覆盖；探测校验文件这种预期可能 404 的请求传 tries=1。
fetch_url() {
    _u_url=$1
    _u_out=$2
    _u_tries=${3:-5}
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry "$_u_tries" --retry-all-errors --retry-delay 2 \
            --connect-timeout 15 -o "$_u_out" "$_u_url"
    elif command -v wget >/dev/null 2>&1; then
        wget --tries="$_u_tries" -O "$_u_out" "$_u_url"
    else
        echo "fetch_gcc8: 需要 curl 或 wget 之一来下载 $_u_url" >&2
        return 1
    fi
}
# ==== END fn=fetch_url ====

# ==== BEGIN fn=verify_checksum ====
# Try <pkg>.md5 / <pkg>.sha256 (checksum file carries the full package name,
# no extra ".tar.xz" suffix) and validate when found. Missing checksum is a
# warning, not a failure: the post-extract self-check is authoritative.
verify_checksum() {
    _c_pkg=$1
    _c_file=$2
    _c_base=$3
    for _c_sum in sha256 md5; do
        for _c_name in "$_c_pkg.$_c_sum" "${_c_pkg%.*}.$_c_sum"; do
            if fetch_url "$_c_base/$_c_name" "$_c_file.$_c_sum" 1 2>/dev/null; then
                _c_hash=$(cut -d' ' -f1 <"$_c_file.$_c_sum")
                case "$_c_sum" in
                    sha256) _c_got=$(sha256sum "$_c_file" | cut -d' ' -f1) ;;
                    md5) _c_got=$(md5sum "$_c_file" | cut -d' ' -f1) ;;
                esac
                if [ "$_c_got" = "$_c_hash" ]; then
                    echo "fetch_gcc8: $_c_sum 校验通过 ($_c_name)"
                    return 0
                fi
                echo "fetch_gcc8: $_c_sum 校验失败 ($_c_name: 期望 $_c_hash 实际 $_c_got)" >&2
                return 1
            fi
            rm -f "$_c_file.$_c_sum"
        done
    done
    echo "fetch_gcc8: 未找到校验文件，跳过下载校验（以解压后自检为准）"
    return 0
}
# ==== END fn=verify_checksum ====

# ==== BEGIN fn=self_check ====
# The toolchain must be old-world: compile a stub and require e_flags bit6 clear.
self_check() {
    _s_cc=$1
    _s_tmp=$(mktemp -d) || return 1
    printf 'int main(void){return 0;}\n' >"$_s_tmp/x.c"
    if ! "$_s_cc" -o "$_s_tmp/x" "$_s_tmp/x.c" >/dev/null 2>&1; then
        echo "fetch_gcc8: 自检失败，$_s_cc 无法编译测试程序" >&2
        rm -rf "$_s_tmp"
        return 1
    fi
    _s_b=$(od -An -tx1 -j48 -N1 "$_s_tmp/x" | tr -d ' \n')
    rm -rf "$_s_tmp"
    if [ $((0x$_s_b & 0x40)) -ne 0 ]; then
        echo "fetch_gcc8: 自检失败，工具链产出 e_flags=0x$_s_b（新世界），需要旧世界 0x03" >&2
        return 1
    fi
    echo "fetch_gcc8: 自检通过（旧世界产物 e_flags=0x$_s_b）"
}
# ==== END fn=self_check ====

# ==== BEGIN fn=main ====
main() {
    _d=${1:-.toolchain/gcc8-loongarch64}
    _base=${GCC8_URL:-https://ftp.loongnix.cn/toolchain/gcc/release/loongarch/gcc8}
    _pkg=${GCC8_PKG:-loongson-gnu-toolchain-8.3-x86_64-loongarch64-linux-gnu-rc1.6.tar.xz}

    _dl=$(dirname "$_d")/dl
    mkdir -p "$_dl" || return 1

    _tgz="$_dl/$_pkg"
    if [ ! -f "$_tgz" ]; then
        echo "fetch_gcc8: 下载 $_base/$_pkg ..."
        if ! fetch_url "$_base/$_pkg" "$_tgz.part"; then
            echo "fetch_gcc8: 下载失败。请手工下载 $_base/$_pkg 解压到 $_d 或设置 GCC8_DIR=" >&2
            rm -f "$_tgz.part"
            return 1
        fi
        verify_checksum "$_pkg" "$_tgz.part" "$_base" || { rm -f "$_tgz.part"; return 1; }
        mv "$_tgz.part" "$_tgz"
    fi

    _stage="$_dl/extract.$$"
    rm -rf "$_stage"
    mkdir -p "$_stage"
    if ! tar -xJf "$_tgz" -C "$_stage"; then
        echo "fetch_gcc8: 解压失败（tar/xz 不支持 .tar.xz，或缓存包已损坏）；已删除缓存包，请重试" >&2
        rm -rf "$_stage"
        rm -f "$_tgz"
        return 1
    fi

    _root=$(find "$_stage" -maxdepth 3 -type f -name 'loongarch64-linux-gnu-gcc' -path '*/bin/*' | head -1)
    if [ -z "$_root" ]; then
        echo "fetch_gcc8: 解压结果里没有 bin/loongarch64-linux-gnu-gcc" >&2
        rm -rf "$_stage"
        return 1
    fi
    _root=$(dirname "$(dirname "$_root")")

    rm -rf "$_d"
    mkdir -p "$(dirname "$_d")"
    mv "$_root" "$_d"
    rm -rf "$_stage"

    self_check "$_d/bin/loongarch64-linux-gnu-gcc" || { rm -rf "$_d"; return 1; }
    echo "fetch_gcc8: 已安装到 $_d"
}
# ==== END fn=main ====

main "$@"
