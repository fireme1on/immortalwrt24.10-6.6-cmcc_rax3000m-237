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

# --- Proxy: Rust stack (clash-rs + nikki-rs) --------------------------------
for package in \
  clash-rs nikki-rs luci-app-nikki-rs luci-i18n-nikki-rs-zh-cn yq kmod-dummy \
  kmod-nft-socket oxidns luci-app-oxidns luci-i18n-oxidns-zh-cn \
  luci-app-ramfree luci-i18n-ramfree-zh-cn; do
  enable "$package"
done

# oxidns core: prebuilt aarch64 musl binary + default config.
mkdir -p package/oxidns
cat > package/oxidns/Makefile <<'OXIDNS_EOF'
#
# OxiDNS (prebuilt aarch64 binary from upstream releases)
#
# Core binary and default config only; routing/upstream/DNS policy is
# configured by the user through LuCI or YAML.
#
include $(TOPDIR)/rules.mk

PKG_NAME:=oxidns
PKG_VERSION:=1.7.1
PKG_RELEASE:=1

PKG_SOURCE:=oxidns-aarch64-unknown-linux-musl.tar.gz
PKG_SOURCE_URL:=https://github.com/svenshi/oxidns/releases/download/v$(PKG_VERSION)
PKG_HASH:=2e58721f840c3a4f1b92ed953857f14a65d2e825f8072917c262f7e34e2f21bd

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk

define Package/oxidns
  SECTION:=net
  CATEGORY:=Network
  TITLE:=OxiDNS core (Rust DNS engine)
  URL:=https://github.com/svenshi/oxidns
  # The upstream release only ships an aarch64 (musl) binary, so keep the package
  # unselectable on other architectures instead of packaging a foreign binary.
  DEPENDS:=+ca-bundle @aarch64
endef

define Package/oxidns/description
  Installs the OxiDNS binary and the default config.yaml shipped in the
  upstream release archive.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(TAR) -xzf $(DL_DIR)/$(PKG_SOURCE) -C $(PKG_BUILD_DIR)
endef

define Build/Compile
	true
endef

define Package/oxidns/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/oxidns $(1)/usr/bin/oxidns

	$(INSTALL_DIR) $(1)/etc/oxidns
	$(INSTALL_CONF) $(PKG_BUILD_DIR)/config.yaml $(1)/etc/oxidns/config.yaml
	# Keep the management API local-only; LuCI reaches it through rpcd.
	$(SED) 's|^    listen: ".*"|    listen: "127.0.0.1:9199"|' $(1)/etc/oxidns/config.yaml
	# Built-in WebUI is not installed; drop the api.http.webui block so oxidns
	# does not try to serve a missing directory.
	$(SED) '/^    webui:$$/,/^      root:/d' $(1)/etc/oxidns/config.yaml

	# config and downloaded rule sets live outside /etc/config, so register them
	# with sysupgrade or every flash resets DNS policy to the packaged default
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	printf '/etc/oxidns/\n' > $(1)/lib/upgrade/keep.d/oxidns
endef

$(eval $(call BuildPackage,oxidns))
OXIDNS_EOF

# ---------------------------------------------------------------------------
# Upgrade Go-based packages to the newest release still buildable with the
# stock 24.10 Go 1.23.12 toolchain (no third-party Go feed needed).
#   frp       0.51.3 -> 0.64.0   (0.65+ requires Go 1.24)
#   ddns-go   6.11.2 -> 6.12.1   (6.13+ requires Go 1.25)
# Web dashboard assets are prebuilt in these release tarballs.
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
  # Embed master's 1.16.2-compatible patches directly (no external files to forget).
  mkdir -p "feeds/packages/net/zerotier/patches"
  cat > "feeds/packages/net/zerotier/patches/0001-fix-miniupnpc-natpmp-include-path.patch" <<'PATCH_EOF'
From 7d8541e66196e1429af49947aa9d283cb923d260 Mon Sep 17 00:00:00 2001
From: Moritz Warning <moritzwarning@web.de>
Date: Fri, 12 Sep 2025 11:07:23 +0200
Subject: [PATCH 1/6] fix miniupnpc natpmp include path

---
 make-linux.mk | 6 +++---
 1 file changed, 3 insertions(+), 3 deletions(-)

--- a/make-linux.mk
+++ b/make-linux.mk
@@ -41,8 +41,8 @@ TIMESTAMP=$(shell date +"%Y%m%d%H%M")
 # otherwise build into binary as done on Mac and Windows.
 ONE_OBJS+=osdep/PortMapper.o
 override DEFS+=-DZT_USE_MINIUPNPC
-MINIUPNPC_IS_NEW_ENOUGH=$(shell grep -sqr '.*define.*MINIUPNPC_VERSION.*"2..*"' /usr/include/miniupnpc/miniupnpc.h && echo 1)
-#MINIUPNPC_IS_NEW_ENOUGH=$(shell grep -sqr '.*define.*MINIUPNPC_VERSION.*"2.."' /usr/include/miniupnpc/miniupnpc.h && echo 1)
+MINIUPNPC_IS_NEW_ENOUGH=$(shell grep -sqr '.*define.*MINIUPNPC_VERSION.*"2..*"' $(STAGING_DIR)/usr/include/miniupnpc/miniupnpc.h && echo 1)
+#MINIUPNPC_IS_NEW_ENOUGH=$(shell grep -sqr '.*define.*MINIUPNPC_VERSION.*"2.."' $(STAGING_DIR)/usr/include/miniupnpc/miniupnpc.h && echo 1)
 ifeq ($(MINIUPNPC_IS_NEW_ENOUGH),1)
 	override DEFS+=-DZT_USE_SYSTEM_MINIUPNPC
 	LDLIBS+=-lminiupnpc
@@ -50,7 +50,7 @@ else
 	override DEFS+=-DMINIUPNP_STATICLIB -DMINIUPNPC_SET_SOCKET_TIMEOUT -DMINIUPNPC_GET_SRC_ADDR -D_BSD_SOURCE -D_DEFAULT_SOURCE -D_XOPEN_SOURCE=600 -DOS_STRING="\"Linux\"" -DMINIUPNPC_VERSION_STRING="\"2.0\"" -DUPNP_VERSION_STRING="\"UPnP/1.1\"" -DENABLE_STRNATPMPERR
 	ONE_OBJS+=ext/miniupnpc/connecthostport.o ext/miniupnpc/igd_desc_parse.o ext/miniupnpc/minisoap.o ext/miniupnpc/minissdpc.o ext/miniupnpc/miniupnpc.o ext/miniupnpc/miniwget.o ext/miniupnpc/minixml.o ext/miniupnpc/portlistingparse.o ext/miniupnpc/receivedata.o ext/miniupnpc/upnpcommands.o ext/miniupnpc/upnpdev.o ext/miniupnpc/upnperrors.o ext/miniupnpc/upnpreplyparse.o
 endif
-ifeq ($(wildcard /usr/include/natpmp.h),)
+ifeq ($(wildcard $(STAGING_DIR)/usr/include/natpmp.h),)
 	ONE_OBJS+=ext/libnatpmp/natpmp.o ext/libnatpmp/getgateway.o
 else
 	LDLIBS+=-lnatpmp
PATCH_EOF
  cat > "feeds/packages/net/zerotier/patches/0002-remove-PIE-options.patch" <<'PATCH_EOF'
From 43993df3a98d1f832b7596cd528249cb3534ed88 Mon Sep 17 00:00:00 2001
From: Moritz Warning <moritzwarning@web.de>
Date: Fri, 12 Sep 2025 11:12:27 +0200
Subject: [PATCH 2/6] remove PIE options

---
 make-linux.mk | 6 +++---
 1 file changed, 3 insertions(+), 3 deletions(-)

--- a/make-linux.mk
+++ b/make-linux.mk
@@ -359,7 +359,7 @@ ifeq ($(ZT_CONTROLLER),1)
 endif
 
 # ARM32 hell -- use conservative CFLAGS
-ifeq ($(ZT_ARCHITECTURE),3)
+ifeq (0,3)
 	ifeq ($(shell if [ -e /usr/bin/dpkg ]; then dpkg --print-architecture; fi),armel)
 		override CFLAGS+=-march=armv5t -mfloat-abi=soft -msoft-float -mno-unaligned-access -marm
 		override CXXFLAGS+=-march=armv5t -mfloat-abi=soft -msoft-float -mno-unaligned-access -marm
@@ -390,8 +390,8 @@ ifeq ($(ZT_USE_ARM32_NEON_ASM_CRYPTO),1)
 endif
 
 # Position Independence
-override CFLAGS+=-fPIC -fPIE
-override CXXFLAGS+=-fPIC -fPIE
+#override CFLAGS+=-fPIC -fPIE
+#override CXXFLAGS+=-fPIC -fPIE
 
 # Non-executable stack
 override LDFLAGS+=-Wl,-z,noexecstack
PATCH_EOF
  cat > "feeds/packages/net/zerotier/patches/0003-fix-compilation-for-arm_cortex-a7-neon.patch" <<'PATCH_EOF'
From 02bd2334eb3d623f4af0afb5ec14e90410ad309b Mon Sep 17 00:00:00 2001
From: Moritz Warning <moritzwarning@web.de>
Date: Fri, 12 Sep 2025 10:35:32 +0200
Subject: [PATCH 3/6] fix compilation for arm_cortex a7 neon

---
 node/Constants.hpp | 2 +-
 1 file changed, 1 insertion(+), 1 deletion(-)

--- a/node/Constants.hpp
+++ b/node/Constants.hpp
@@ -118,7 +118,7 @@
 #include <xmmintrin.h>
 #endif
 
-#if (defined(__ARM_NEON) || defined(__ARM_NEON__) || defined(ZT_ARCH_ARM_HAS_NEON))
+#if (defined(__aarch64__) || defined(ZT_ARCH_ARM_HAS_NEON))
 #if (defined(__APPLE__) && ! defined(__LP64__)) || (defined(__ANDROID__) && defined(__arm__))
 #ifdef ZT_ARCH_ARM_HAS_NEON
 #undef ZT_ARCH_ARM_HAS_NEON
PATCH_EOF
  cat > "feeds/packages/net/zerotier/patches/0004-add-missing-libatomic.patch" <<'PATCH_EOF'
From 3c4f6d71dde297be573e28d3027e2ce51c82c238 Mon Sep 17 00:00:00 2001
From: Moritz Warning <moritzwarning@web.de>
Date: Fri, 12 Sep 2025 11:15:43 +0200
Subject: [PATCH 4/6] add missing libatomic

---
 make-linux.mk | 2 +-
 1 file changed, 1 insertion(+), 1 deletion(-)

--- a/make-linux.mk
+++ b/make-linux.mk
@@ -11,7 +11,7 @@ endif
 
 INCLUDES?=-Irustybits/target -isystem ext -Iext/prometheus-cpp-lite-1.0/core/include -Iext-prometheus-cpp-lite-1.0/3rdparty/http-client-lite/include -Iext/prometheus-cpp-lite-1.0/simpleapi/include
 DEFS?=
-LDLIBS?=
+LDLIBS?=-latomic
 DESTDIR?=
 EXTRA_DEPS?=
 
PATCH_EOF
  cat > "feeds/packages/net/zerotier/patches/0005-remove-noexecstack.patch" <<'PATCH_EOF'
From 74e9711e4dbab4f8323a7081915d7d95aa04967b Mon Sep 17 00:00:00 2001
From: Moritz Warning <moritzwarning@web.de>
Date: Fri, 12 Sep 2025 11:17:47 +0200
Subject: [PATCH 5/6] remove noexecstack

---
 make-linux.mk | 2 +-
 1 file changed, 1 insertion(+), 1 deletion(-)

--- a/make-linux.mk
+++ b/make-linux.mk
@@ -394,7 +394,7 @@ endif
 #override CXXFLAGS+=-fPIC -fPIE
 
 # Non-executable stack
-override LDFLAGS+=-Wl,-z,noexecstack
+#override LDFLAGS+=-Wl,-z,noexecstack
 
 .PHONY: all
 all:	one
PATCH_EOF
  cat > "feeds/packages/net/zerotier/patches/0006-add-support-for-miniupnpc-2.2.8.patch" <<'PATCH_EOF'
From 102ea404b6ee0099c43e8058366b19ce92c4e4c7 Mon Sep 17 00:00:00 2001
From: Moritz Warning <moritzwarning@web.de>
Date: Thu, 18 Sep 2025 23:21:53 +0200
Subject: [PATCH 6/6] add support for miniupnpc 2.2.8

---
 osdep/PortMapper.cpp | 6 ++++++
 1 file changed, 6 insertions(+)

--- a/osdep/PortMapper.cpp
+++ b/osdep/PortMapper.cpp
@@ -222,7 +222,13 @@ class PortMapperImpl {
 					OSUtils::ztsnprintf(inport, sizeof(inport), "%d", localPort);
 
 					int foundValidIGD = 0;
+
+#if MINIUPNPC_API_VERSION < 18
 					if ((foundValidIGD = UPNP_GetValidIGD(devlist, &urls, &data, lanaddr, sizeof(lanaddr))) && (lanaddr[0])) {
+#else
+					if ((foundValidIGD = UPNP_GetValidIGD(devlist, &urls, &data, lanaddr, sizeof(lanaddr), NULL, 0)) && (lanaddr[0])) {
+#endif
+
 #ifdef ZT_PORTMAPPER_TRACE
 						PM_TRACE("PortMapper: UPnP: my LAN IP address: %s" ZT_EOL_S, lanaddr);
 #endif
PATCH_EOF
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
# Defaults (based on shiyu1314/openwrt-rax3000m)
# ---------------------------------------------------------------------------

# --- IPv6: reload odhcpd after LAN ifup -------------------------------------
# Work around stale IPv6 routes/RA after LAN comes up.
mkdir -p files/etc/hotplug.d/iface
cat > files/etc/hotplug.d/iface/99-odhcpd-hup <<'EOF'
#!/bin/sh
[ "$INTERFACE" = "lan" ] && [ "$ACTION" = "ifup" ] && (
  sleep 3
  kill -HUP "$(pgrep odhcpd)" 2>/dev/null
) &
EOF
chmod +x files/etc/hotplug.d/iface/99-odhcpd-hup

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
disable luci-theme-shadcn
enable luci-theme-m3e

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
