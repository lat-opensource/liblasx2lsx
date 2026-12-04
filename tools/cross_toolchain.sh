#!/bin/sh
# SPDX-License-Identifier: MIT
#
# 探测 loongarch64 交叉工具链，取代硬编码的 gcc-14-... 包名/版本：
#   tools/cross_toolchain.sh gcc   打印本机可用的最新交叉 gcc 路径
#   tools/cross_toolchain.sh as    打印对应的交叉汇编器路径
#   tools/cross_toolchain.sh apt   （仅 Debian 容器）从 apt 探测并安装最高可用版本
# 退出：0 成功（stdout 只有一行结果），失败非零退出并把原因写到 stderr
set -u

# ==== BEGIN fn=find_tool ====
# find_tool <gcc|as> —— 从高到低扫描 loongarch64-linux-gnu-<tool>[-<N>]（N∈[13,20]，
# -mfrecipe 需要 GCC ≥ 13），命中即打印路径；没有带版本号的回落到不带版本号的名字。
find_tool() {
    _f_kind=$1
    _f_name="loongarch64-linux-gnu-$_f_kind"
    _f_n=20
    while [ "$_f_n" -ge 13 ]; do
        if command -v "$_f_name-$_f_n" >/dev/null 2>&1; then
            command -v "$_f_name-$_f_n"
            return 0
        fi
        _f_n=$((_f_n - 1))
    done
    if command -v "$_f_name" >/dev/null 2>&1; then
        command -v "$_f_name"
        return 0
    fi
    return 1
}
# ==== END fn=find_tool ====

# ==== BEGIN fn=apt_install ====
# apt_install —— 依次探测 gcc-15/14/13-loongarch64-linux-gnu，装第一个可用的；
# 全不可用时直接失败，绝不静默回落到其它编译器。
apt_install() {
    if ! ls /var/lib/apt/lists/*.Packages >/dev/null 2>&1; then
        echo "cross_toolchain: apt 索引为空，先执行 apt-get update ..." >&2
        apt-get update -q || return 1
    fi
    _a_v=15
    while [ "$_a_v" -ge 13 ]; do
        if apt-cache show "gcc-$_a_v-loongarch64-linux-gnu" >/dev/null 2>&1; then
            echo "cross_toolchain: apt 探测到 gcc-$_a_v-loongarch64-linux-gnu，安装中 ..." >&2
            apt-get install -y --no-install-recommends \
                "gcc-$_a_v-loongarch64-linux-gnu" libc6-dev-loong64-cross || return 1
            find_tool gcc || return 1
            return 0
        fi
        _a_v=$((_a_v - 1))
    done
    echo "cross_toolchain: apt 里没有 gcc-{15,14,13}-loongarch64-linux-gnu" >&2
    return 1
}
# ==== END fn=apt_install ====

# ==== BEGIN fn=main ====
main() {
    _m_mode=${1:-gcc}
    case "$_m_mode" in
        gcc|as)
            find_tool "$_m_mode" || {
                echo "cross_toolchain: 没有找到可用的 loongarch64-linux-gnu-$_m_mode（需要 GCC ≥ 13）" >&2
                return 1
            }
            ;;
        apt)
            apt_install
            ;;
        *)
            echo "用法: $0 gcc|as|apt" >&2
            return 1
            ;;
    esac
}
# ==== END fn=main ====

main "$@"
