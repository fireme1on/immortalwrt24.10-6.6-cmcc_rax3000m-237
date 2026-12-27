#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part1.sh
# Description: OpenWrt DIY script part 1 (Before Update feeds)
#
set -euo pipefail

# warp must export its headers before automatic build-directory cleanup;
# mt_wifi consumes them later through the target staging directory.
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
patch --batch --forward --fuzz=0 -p1 < "$script_dir/patches/mtk-warp-stage-headers.patch"

# Rust proxy stack: clash-rs + nikki-rs + luci-app-nikki-rs.
echo 'src-git nikki_rs https://github.com/CHKayanami/OpenWrt-nikki-rs.git;main' >> feeds.conf.default

# ---------------------------------------------------------------------------
# Third-party packages
# Cloned into package/ and picked up automatically by the build system.
# Everything else (DDNS-Go, frps, ksmbd, WireGuard, vlmcsd, luci-app-ramfree)
# comes from the stock ImmortalWrt packages/luci feeds and needs no clone.
# ---------------------------------------------------------------------------

# luci-theme-m3e: Material 3 Expressive LuCI theme (the only default theme).
# https://github.com/pasical/luci-theme-m3e
git clone --depth 1 https://github.com/pasical/luci-theme-m3e package/luci-theme-m3e

# luci-app-oxidns: single-package repo, cloned directly into package/.
# https://github.com/svenshi/luci-app-oxidns
git clone --depth 1 https://github.com/svenshi/luci-app-oxidns package/luci-app-oxidns

