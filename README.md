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
| 适配机型 | CMCC RAX3000M（仅此一款，不含其它 filogic 机型） |
| 管理地址 | `192.168.31.1` |
| 登录 | 用户名 `root` |
| WiFi | `RAXwifi`（2.4G）/ `RAXwifi_5G`（5G）|
| TTYD | 网页终端 |
| 默认主题 | luci-theme-shadcn |

## 集成插件

| 插件 | 说明 | 上游 |
| --- | --- | --- |
| PassWall | 科学平台 | 官方 feed |
| ksmbd | 内核态 SMB 文件共享 | 官方 feed |
| hd-idle | 硬盘休眠 | 官方 feed |
| DDNS-Go | 多服务商动态域名解析 | 官方 feed |
| frps | FRP 内网穿透服务端 | 官方 feed |
| WireGuard | VPN 协议与 LuCI 接口 | 官方 feed |
| vlmcsd | 用于激活 Windows/Office | 官方 feed |
| ZeroTier | 虚拟局域网 | 官方 feed |
| TTYD | 网页终端 | 官方 feed |
| iPerf3 | 内网测速 | 官方 feed |
| UPnP | 端口自动映射 | 官方 feed |
| luci-theme-shadcn | shadcn/ui 风格现代侧边栏主题 | [eamonxg/luci-theme-shadcn](https://github.com/eamonxg/luci-theme-shadcn) |

## 下载与刷机

1. 前往 [Releases](https://github.com/fireme1on/immortalwrt24.10-6.6-cmcc_rax3000m-237/releases) 下载最新版 `*-sysupgrade.bin`；
2. 在 Breed / U-Boot 下刷入；
3. 首次启动后浏览器打开 `192.168.31.1`，用户名 `root`，密码留空登录；WiFi 为 `RAXwifi`（2.4G）/ `RAXwifi_5G`（5G），默认无密码。

> 刷机有变砖风险，请确保手头有 Breed 或编程器救砖手段。**首次刷入建议先备份原厂固件 / EEPROM。**

### 外接硬盘与文件共享

固件已内置 USB 存储驱动及 ext4 / NTFS3 / exFAT / FAT32 文件系统模块。插上硬盘后：

1. 在 **系统 → 挂载点** 确认硬盘已挂载（例如 `/mnt/sda1`）；
2. 在 **网络存储 → Network Shares** 里新建共享，路径填上面的挂载点；
3. 需要按时间停转硬盘时，在 **硬盘休眠** 里设置设备与空闲分钟数。

ksmbd 共享的是**挂载点路径**，不是设备节点；硬盘没挂上时，共享目录会是空的。若开了 Time Machine 或频繁读写，建议把休眠时间设到 30 分钟以上。

## 自行构建

本仓库使用 GitHub Actions 自动编译，构建流程定义在 [`.github/workflows/openwrt-builder.yml`](.github/workflows/openwrt-builder.yml)。

### 触发构建

- `Actions` → `Build OpenWrt` → `Run workflow`，构建完成后固件自动发布到 Releases，同时保留 Artifacts 备份。

### 自定义固件

| 文件 | 用途 | 执行时机 |
| --- | --- | --- |
| [`.config`](.config) | 编译配置：目标机型、内核模块、插件开关 | feeds 安装后载入 |
| [`diy-part1.sh`](diy-part1.sh) | 添加第三方软件源（当前为 luci-theme-shadcn） | feeds 更新**之前** |
| [`diy-part2.sh`](diy-part2.sh) | 修改默认设置、在 `make defconfig` 前强制同步插件开关与默认主题 | feeds 更新**之后** |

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
├── diy-part1.sh                   # 第三方软件源
├── diy-part2.sh                   # 插件开关
├── scripts/                       # 构建辅助脚本
├── tests/                         # 构建检查脚本
└── README.md
```

## 致谢

- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) —— 工作流模板
- [padavanonly](https://github.com/padavanonly/immortalwrt-mt798x-6.6) —— mt798x 机型源码维护
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt) / [OpenWrt](https://github.com/openwrt/openwrt)
- [eamonxg](https://github.com/eamonxg/luci-theme-shadcn) —— shadcn/ui 风格主题
- [shiyu1314](https://github.com/shiyu1314/openwrt-rax3000m) —— ttyd/IP/WiFi 默认值参考

## 免责声明

本固件仅供学习交流使用。请遵守当地法律法规，代理类插件请勿用于非法用途。因刷机造成的任何设备损坏或数据丢失，作者不承担责任。

## 协议

[MIT](LICENSE)
