#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#
set -euo pipefail

# ---------------------------------------------------------------------------
# .config plugin selection (enforced here, before `make defconfig`)
# The repo-root .config carries the same selection; enforcing it here keeps
# the build correct even if the .config was regenerated via menuconfig.
#
# Force a CONFIG_PACKAGE_* symbol to y or "not set" regardless of its
# current form. Unknown symbols are still written; `make defconfig` drops
# them, which is how a removed third-party package is handled.
# ---------------------------------------------------------------------------
set_package() {
  local name="$1" state="$2"
  sed -i "/^CONFIG_PACKAGE_${name}=/d; /^# CONFIG_PACKAGE_${name} is not set$/d" .config
  if [ "$state" = y ]; then
    echo "CONFIG_PACKAGE_${name}=y" >> .config
  else
    echo "# CONFIG_PACKAGE_${name} is not set" >> .config
  fi
}
enable()  { set_package "$1" y; }
disable() { set_package "$1" n; }

# --- Remove: HomeProxy / EasyTier / sing-box stack --------------------------
# sing-box is gone, so the sing-box Go 1.25 override is no longer needed:
# ddns-go 6.11.2 requires Go >= 1.23.6 and xray-core 25.2.21 requires
# Go >= 1.23, both covered by the stock 24.10 feed's Go 1.23.12.
for package in luci-app-homeproxy easytier luci-app-easytier sing-box sing-box-tiny; do
  disable "$package"
done

# --- Remove: USB printer and USB network adapters ---------------------------
for package in \
  kmod-usb-printer luci-app-usb-printer luci-i18n-usb-printer-zh-cn \
  p910nd luci-app-p910nd \
  kmod-usb-net kmod-usb-net-cdc-ether kmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm; do
  disable "$package"
done

# --- Add: ksmbd (kernel SMB server) -----------------------------------------
for package in kmod-fs-ksmbd ksmbd-server ksmbd-hotplug wsdd2 luci-app-ksmbd; do
  enable "$package"
done

# --- Add: DDNS-Go, frp server, WireGuard, KMS server, hard drive idle -------
for package in \
  ddns-go luci-app-ddns-go \
  frps luci-app-frps \
  kmod-wireguard wireguard-tools luci-proto-wireguard rpcd-mod-wireguard \
  vlmcsd luci-app-vlmcsd \
  hd-idle luci-app-hd-idle lsblk; do
  enable "$package"
done

# --- Add: PassWall with Xray core only ---------------------------------------
enable luci-app-passwall
enable luci-app-passwall_INCLUDE_Xray
for option in \
  Haproxy Hysteria NaiveProxy Shadowsocks_Rust_Client Shadowsocks_Rust_Server \
  Shadow_TLS Simple_Obfs SingBox tuic_client V2ray_Geodata V2ray_Geoview \
  V2ray_Plugin Xray_Plugin; do
  disable "luci-app-passwall_INCLUDE_${option}"
done

# Note: the previous PassWall feed-link removal is intentionally dropped.
# PassWall is now a selected package. The Kconfig cycle from the old feed
# menu was tied to HomeProxy's sing-box upgrade, which is no longer applied.

# ---------------------------------------------------------------------------
# Upgrade Go-based packages to the newest release still buildable with the
# stock 24.10 Go 1.23.12 toolchain (no third-party Go feed needed).
#   frp       0.51.3 -> 0.64.0   (0.65+ requires Go 1.24)
#   ddns-go   6.11.2 -> 6.12.1   (6.13+ requires Go 1.25)
# xray-core is left at 25.2.21: 25.3+ requires Go 1.24, so no newer version
# fits Go 1.23. Web dashboard assets are prebuilt in these release tarballs.
# ---------------------------------------------------------------------------
frp_makefile="feeds/packages/net/frp/Makefile"
if [ -f "$frp_makefile" ]; then
  sed -i \
    -e 's|^PKG_VERSION:=.*|PKG_VERSION:=0.64.0|' \
    -e 's|^PKG_HASH:=.*|PKG_HASH:=c755c0aaeec3999cb259a312f3327db205a834abf0beeb6410dcdc818d9719a4|' \
    "$frp_makefile"
  # frp 0.52+ switched configs from INI to TOML; conf/*_full.ini no longer
  # exists in the tarball. Drop the stale install line (upstream's newer
  # Makefile removed it too) or the package build fails with "cannot stat".
  sed -i '/INSTALL_DATA.*conf\/\$(2)_full\.ini/d' "$frp_makefile"
else
  echo "WARNING: $frp_makefile not found; frp upgrade not applied" >&2
fi

ddns_go_makefile="feeds/packages/net/ddns-go/Makefile"
if [ -f "$ddns_go_makefile" ]; then
  sed -i \
    -e 's|^PKG_VERSION:=.*|PKG_VERSION:=6.12.1|' \
    -e 's|^PKG_HASH:=.*|PKG_HASH:=8e6cf10808f5e89f6527f42f37e55c275f4ae17738f6836c8e9cb5e4318fff43|' \
    "$ddns_go_makefile"
else
  echo "WARNING: $ddns_go_makefile not found; ddns-go upgrade not applied" >&2
fi

# zerotier is C++ (not Go bound): upgrade to 1.16.2, the version packaged by
# upstream OpenWrt master. 24.10's bundled patches target 1.14.1 and fail to
# apply (line offsets changed), so replace them with the master versions
# shipped in patches/zerotier-1.16.2/ of this repo. Add ZT_NONFREE=0 since
# 1.16 moved the controller code into nonfree/.
zt_makefile="feeds/packages/net/zerotier/Makefile"
if [ -f "$zt_makefile" ]; then
  sed -i \
    -e 's|^PKG_VERSION:=.*|PKG_VERSION:=1.16.2|' \
    -e 's|^PKG_RELEASE:=.*|PKG_RELEASE:=2|' \
    -e 's|^PKG_HASH:=.*|PKG_HASH:=2c607f573c6e38815433af289d364a689a203b18b51125f06c4472014d0657f0|' \
    -e 's|^PKG_LICENSE:=.*|PKG_LICENSE:=MPL-2.0|' \
    -e '/ZT_EMBEDDED=1/a\	ZT_NONFREE=0 \\' \
    "$zt_makefile"
  script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
  zt_patch_dir="$script_dir/patches/zerotier-1.16.2"
  if [ -d "$zt_patch_dir" ]; then
    cp -f "$zt_patch_dir"/*.patch feeds/packages/net/zerotier/patches/
  else
    echo "WARNING: $zt_patch_dir not found; zerotier 1.16.2 patches not replaced" >&2
  fi
else
  echo "WARNING: $zt_makefile not found; zerotier upgrade not applied" >&2
fi

# ---------------------------------------------------------------------------
# Avoid Kconfig self-dependency false alarms from unused feed packages.
# Several 24.10 packages (dnsdist, snort3, knot-resolver, openappid) declare
# PROVIDES equal to their own name, which the buildroot turns into a
# "symbol PACKAGE_x depends on PACKAGE_x" cycle. In strict defconfig mode
# (--fatalrecursive) this aborts configuration. None of these are selected
# for this firmware, so drop their feed links before defconfig runs.
# ---------------------------------------------------------------------------
for unused in dnsdist dnsdist-full snort3 knot-resolver openappid; do
  if [ -L "package/feeds/packages/$unused" ]; then
    rm -f "package/feeds/packages/$unused"
  fi
done

# ---------------------------------------------------------------------------
# Defaults (based on shiyu1314/openwrt-rax3000m, branch 25.12)
# ---------------------------------------------------------------------------

# --- ttyd: passwordless login on LAN ----------------------------------------
# Same fix as the reference project: run /bin/login with -f root so the
# web terminal does not prompt for a password when accessed from the LAN.
ttyd_config="feeds/packages/utils/ttyd/files/ttyd.config"
if [ -f "$ttyd_config" ]; then
  sed -i 's|/bin/login|/bin/login -f root|g' "$ttyd_config"
else
  echo "WARNING: $ttyd_config not found; ttyd passwordless login not applied" >&2
fi

# --- Default LAN IP: 192.168.31.1 -------------------------------------------
# config_generate is the script that bakes the static LAN address into
# /etc/config/network on first boot. The stock value for this board is
# 192.168.6.1 (see the `lan` case in generate_static_network).
config_generate="package/base-files/files/bin/config_generate"
if [ -f "$config_generate" ]; then
  sed -i 's/192\.168\.6\.1/192.168.31.1/g' "$config_generate"
else
  echo "WARNING: $config_generate not found; default LAN IP not applied" >&2
fi

# --- WiFi SSIDs and open (no password) defaults -----------------------------
# mtwifi.sh is the mtwifi-cfg script that generates /etc/config/wireless on
# first boot. Stock values are ImmortalWrt-2.4G / ImmortalWrt-5G with
# encryption=none already. Rename them to RAXwifi / RAXwifi_5G and keep them
# open (explicitly clear any key just in case upstream adds one).
mtwifi_script="package/mtk/applications/mtwifi-cfg/files/mtwifi.sh"
if [ -f "$mtwifi_script" ]; then
  sed -i \
    -e 's/ImmortalWrt-2\.4G/RAXwifi/g' \
    -e 's/ImmortalWrt-5G/RAXwifi_5G/g' \
    "$mtwifi_script"
  # Enforce open network: upstream already emits encryption=none; ensure it
  # stays that way and that no pre-shared key is baked into the interface.
  sed -i 's|^\([[:space:]]*\)set wireless\.default_${dev}\.encryption=.*|\1set wireless.default_${dev}.encryption=none|' "$mtwifi_script"
  sed -i '/set wireless\.default_${dev}\.key=/d' "$mtwifi_script"
else
  echo "WARNING: $mtwifi_script not found; WiFi SSID defaults not applied" >&2
fi

# --- Theme: luci-theme-m3e is the only default theme ------------------------
disable luci-theme-argon
disable luci-app-argon-config
disable luci-theme-shadcn
enable luci-theme-m3e

# Neutralise Argon's uci-default so it cannot claim the default theme.
theme_defaults="feeds/luci/themes/luci-theme-argon/root/etc/uci-defaults/30_luci-theme-argon"
if [ -f "$theme_defaults" ]; then
  sed -i 's|mediaurlbase=/luci-static/argon|mediaurlbase=/luci-static/m3e|g' "$theme_defaults"
fi

# Bake the default into luci-base's shipped config so first boot starts on m3e
# regardless of uci-default ordering (bootstrap only sets it when unset).
luci_base_config="feeds/luci/modules/luci-base/root/etc/config/luci"
if [ -f "$luci_base_config" ]; then
  sed -i 's|option mediaurlbase /luci-static/bootstrap|option mediaurlbase /luci-static/m3e|' "$luci_base_config"
fi

# m3e hides the GridSection rule name via `content: none` on the data-title
# ::before pseudo-element. Restore it so e.g. firewall traffic rules show
# their names (as other themes do). Only target the data-title rule block,
# leaving every other `content: none` (menus, dropdowns, tabs) untouched.
for m3e_css in package/luci-theme-m3e/htdocs/luci-static/m3e*/cascade.css; do
  [ -f "$m3e_css" ] || continue
  # The upstream rule is a two-selector block followed by `content: none;`.
  # Rewrite just that declaration by scoping sed to the selector range.
  sed -i '/cbi-section-table-descr\.named::before/,/}/ s|content: none;|content: attr(data-title);|' "$m3e_css"
done

# Drop OpenClash: no such package in this source tree.
disable luci-app-openclash
