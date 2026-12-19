# SS-NG-R8

ShadowsocksX-NG-R8 macOS 客户端的核心领域词汇表，用于统一代理分发、规则分流与局域网共享相关概念的命名。

## Language

**PAC Rules**:
决定某个网络请求应当走代理还是直连（`DIRECT`）的共享分流规则集合，由 GFWList 与用户自定义规则合并而成。
_Avoid_: 分流表、黑名单规则

**Local PAC**:
仅供本机 macOS 系统使用的 PAC 脚本，基于 **PAC Rules** 将匹配流量转发至本机代理端口。
_Avoid_: 系统 PAC、默认代理脚本

**LAN PAC**:
面向 **PAC Client** 提供的局域网或 Tailscale PAC 脚本链接，与 **Local PAC** 共享完全一致的 **PAC Rules**，但将匹配流量指向可配置的 **LAN Proxy Endpoint**。
_Avoid_: 手机自动 HTTP 代理、局域网代理链接

**PAC Client**:
通过配置 **LAN PAC** 链接实现自动分流的远端设备（如手机、平板或其他局域网/Tailscale 设备）。
_Avoid_: 客户端、手机端

**LAN Proxy Endpoint**:
写入 **LAN PAC** 脚本中的代理协议（`HTTP` / `SOCKS5` / `SOCKS`）与端口组合，直接对应并联动本软件内置管理的本地代理实例。
_Avoid_: 上游代理、转发端口

**LAN PAC Sharing**:
将 **LAN PAC** 及其所指向的内置代理（如适用）向局域网设备开放的可开关能力，其可用性独立于 macOS 当前的系统代理模式。
_Avoid_: 局域网代理模式、手机共享模式

**Tailscale-Gated Routing**:
**LAN PAC** 的可选门控模式：仅当 **PAC Client** 当前已开启 Tailscale 时按 **PAC Rules** 走 **LAN Proxy Endpoint**，未开启时全部直连（`DIRECT`）。
_Avoid_: Tailscale 代理模式、VPN 联动开关
