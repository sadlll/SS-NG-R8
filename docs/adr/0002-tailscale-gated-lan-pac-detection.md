# LAN PAC 使用 Tailscale MagicDNS 解析配合短时缓存检测 PAC Client 的 Tailscale 状态

启用 **Tailscale-Gated Routing** 时，**LAN PAC** 脚本需判断远端 **PAC Client** 当前是否已开启 Tailscale，未开启则立即返回 `DIRECT`。我们在 PAC 脚本内采用「`myIpAddress()` 命中 `100.64.0.0/10` 快速路径 + `dnsResolve` 校验本机 Tailscale MagicDNS 域名是否解析到 `100.64.0.0/10` + 约 5 秒内存缓存」的组合方案，而非仅依赖 `myIpAddress()` 或本机 Mac 侧状态判断。

## Considered Options

- **仅在 PAC 中判断 `isInNet(myIpAddress(), "100.64.0.0", "255.192.0.0")`**：iOS 在 Wi-Fi 环境下即使已开启 Tailscale，`myIpAddress()` 通常仍返回物理局域网地址（如 `192.168.x.x`），导致误判为未开启 Tailscale 而永远走直连。
- **在 Mac 端根据本机 Tailscale 状态动态下发不同 PAC**：无法感知某一台远端 **PAC Client** 自己是否开启了 Tailscale；并且 iOS 会缓存拉取过的 PAC 脚本，客户端关闭 Tailscale 后仍可能继续请求已缓存的代理地址，造成连接超时卡顿。
- **每次 `FindProxyForURL` 都实时做 `dnsResolve` 且不缓存**：单个网页加载几十上百个子资源时，尤其是 Tailscale 关闭后等待 NXDOMAIN，会显著拖慢页面加载。加入约 5 秒的脚本内内存缓存，在性能开销与开关切换响应速度之间取得平衡。

## Consequences

- 依赖用户 Tailnet 开启 Tailscale 默认的 MagicDNS（由本机 `tailscale status --json` 自动获取 `Self.DNSName`，并允许界面手动覆写）。若未开启 MagicDNS，无法自动检测，界面需显式提示。
- **PAC Client** 切换 Tailscale 开关后，在缓存 TTL（约 5 秒）内生效。
