# immortalwrt24.10-6.6-cmcc_rax3000m

[![Build OpenWrt](https://github.com/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237/actions/workflows/openwrt-builder.yml/badge.svg)](https://github.com/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237/actions/workflows/openwrt-builder.yml)
[![GitHub release](https://img.shields.io/github/v/release/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237?include_prereleases&label=%E5%9B%BA%E4%BB%B6%E7%89%88%E6%9C%AC)](https://github.com/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237/releases)
[![License](https://img.shields.io/github/license/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237?label=%E5%8D%8F%E8%AE%AE)](LICENSE)

为 **中国移动定制版 RAX3000M**（CMCC RAX3000M）打造的 ImmortalWrt 固件，基于 `openwrt-24.10` + `6.6` 内核，大功率无线预调，开箱即用。

## 固件信息

| 项目 | 说明 |
| --- | --- |
| 源码 | [padavanonly/immortalwrt-mt798x-6.6](https://github.com/padavanonly/immortalwrt-mt798x-6.6)（`openwrt-24.10-6.6` 分支） |
| 目标平台 | `mediatek/filogic`（MT7981，aarch64） |
| 适配机型 | CMCC RAX3000M |
| 管理地址 | `192.168.31.1` |
| 登录 | 用户名 `root` |
| WiFi | `RAXwifi`（2.4G）/ `RAXwifi_5G`（5G）|
| TTYD | 网页终端 |
| 默认主题 | luci-theme-m3e（Material 3 Expressive） |

## 集成插件

| 插件 | 说明 | 上游 |
| --- | --- | --- |
| nikki-rs / clash-rs | Rust 代理内核（透明代理） | [CHKayanami/OpenWrt-nikki-rs](https://github.com/CHKayanami/OpenWrt-nikki-rs) |
| oxidns | Rust DNS 引擎 + LuCI 面板 | [svenshi/oxidns](https://github.com/svenshi/oxidns)、[svenshi/luci-app-oxidns](https://github.com/svenshi/luci-app-oxidns) |
| luci-app-ramfree | 释放内存 | 官方 feed |
| ksmbd | 内核态 SMB 文件共享 | 官方 feed |
| hd-idle | 硬盘休眠 | 官方 feed |
| DDNS-Go | 多服务商动态域名解析 | 官方 feed |
| frps | FRP 内网穿透服务端（升级到 0.64.0） | 官方 feed |
| WireGuard | VPN 协议与 LuCI 接口 | 官方 feed |
| vlmcsd | 用于激活软件 | 官方 feed |
| ZeroTier | 虚拟局域网（升级到 1.16.2，含适配补丁） | 官方 feed |
| TTYD | 网页终端 | 官方 feed |
| iPerf3 | 内网测速 | 官方 feed |
| UPnP | 端口自动映射 | 官方 feed |
| luci-theme-m3e | Material 3 Expressive 主题 | [pasical/luci-theme-m3e](https://github.com/pasical/luci-theme-m3e) |

## 下载与刷机

1. 前往 [Releases](https://github.com/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237/releases) 下载最新版 `*-sysupgrade.bin`；
2. 在 Breed / U-Boot 下刷入；
3. 首次启动后浏览器打开 `192.168.31.1`，用户名 `root`，密码留空登录；WiFi 为 `RAXwifi`（2.4G）/ `RAXwifi_5G`（5G），默认无密码。

> 刷机有变砖风险，请确保手头有 Breed 或编程器救砖手段。**首次刷入建议先备份原厂固件 / EEPROM。**

## 自行构建

本仓库使用 GitHub Actions 自动编译，构建流程定义在 [`.github/workflows/openwrt-builder.yml`](.github/workflows/openwrt-builder.yml)。

### 触发构建

- `Actions` → `Build OpenWrt` → `Run workflow`，构建完成后固件自动发布到 Releases，同时保留 Artifacts 备份。

### 自定义固件

| 文件 | 用途 | 执行时机 |
| --- | --- | --- |
| [`.config`](.config) | 编译配置：目标机型、内核模块、插件开关 | feeds 安装后载入 |
| [`diy-part1.sh`](diy-part1.sh) | 添加第三方软件源与单包（nikki_rs feed、luci-theme-m3e、luci-app-oxidns） | feeds 更新**之前** |
| [`diy-part2.sh`](diy-part2.sh) | 写入 oxidns 包定义，同步插件开关（启用 nikki-rs、oxidns、ramfree 等，PassWall/Xray 已在 `.config` 关闭），修改默认设置与默认主题 | feeds 更新**之后** |

push后，Actions 会自动开始构建。本地想先验证配置：

```bash
git clone https://github.com/padavanonly/immortalwrt-mt798x-6.6 -b openwrt-24.10-6.6 openwrt
cd openwrt
cp /path/to/.config .config
bash /path/to/diy-part1.sh
./scripts/feeds update -a && ./scripts/feeds install -a
bash /path/to/diy-part2.sh
make defconfig
make menuconfig   # 可视化调整
```

## 仓库结构

```
.
├── .config                        # 编译配置
├── .github/workflows/
│   ├── openwrt-builder.yml        # 固件构建流水线
│   ├── update-checker.yml         # 上游更新检查
│   └── build-diagnostics.yml      # 构建日志错误摘要
├── diy-part1.sh                   # 第三方软件源 / 单包克隆
├── diy-part2.sh                   # 插件开关与默认设置
├── scripts/                       # 构建辅助脚本
├── tests/                         # 构建检查脚本
└── README.md
```

## 致谢

- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) —— 工作流模板
- [padavanonly](https://github.com/padavanonly/immortalwrt-mt798x-6.6) —— mt798x 机型源码维护
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt) / [OpenWrt](https://github.com/openwrt/openwrt)
- [pasical](https://github.com/pasical/luci-theme-m3e) —— Material 3 Expressive 主题
- [CHKayanami/OpenWrt-nikki-rs](https://github.com/CHKayanami/OpenWrt-nikki-rs) —— Rust 代理内核与 LuCI
- [svenshi/oxidns](https://github.com/svenshi/oxidns)、[svenshi/luci-app-oxidns](https://github.com/svenshi/luci-app-oxidns) —— Rust DNS 引擎与 LuCI
- [shiyu1314](https://github.com/shiyu1314/openwrt-rax3000m) —— 部分补丁

## 免责声明

本固件仅供学习交流使用。请遵守当地法律法规，代理类插件请勿用于非法用途。因刷机造成的任何设备损坏或数据丢失，作者不承担责任。

## 协议

[MIT](LICENSE)
