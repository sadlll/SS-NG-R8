# 不做按应用代理，Gemini 这类应用交给用户自行安装的 ProxyBridge

Gemini 这类应用不理会代理启动参数，只能在系统层面接管它们的连接。本项目不提供按应用代理功能。需要时，用户自行安装 ProxyBridge，把应用的 TCP 连接转到本项目的本地 SOCKS5 端口，规则只在 ProxyBridge 里管理。

## Considered Options

- **内置 Network Extension（参考 ProxyBridge 重写）**：透明代理需要 `networkextension` 和 `system-extension.install` 两项受限权限，只有付费 Apple Developer Program 会员或 Developer ID 签名才能获得。本项目发行包是 ad-hoc 签名、未经公证，维护者不打算付费，所以无论代码是否自己写，扩展都加载不了。
- **内置 TUN + root 服务（如打包 sing-box）**：不花钱也能做，但为了代理少数几个应用，要把全机流量导入虚拟网卡。一旦出故障会影响整台机器的网络，还容易和其他 VPN 争夺路由，风险与需求不成比例。
- **联动 ProxyBridge CLI，由本项目生成规则**：ProxyBridge 的扩展同一时间只能由一方控制，本项目一接管，用户在 ProxyBridge 里原有的规则就不再生效，只能合并。但 ProxyBridge 的配置存在它的沙盒容器里，没有对外接口。要读取，就得让本项目获得完全磁盘访问权限，或者每次启动都弹出"访问其他 App 的数据"的授权提示，没法只授权读 ProxyBridge 这一个 App 的数据。要写入，就得改它没有公开的内部格式，有损坏用户配置的风险。改成一次性迁移又需要手动导出，而且之后两边的规则会各自变化。ProxyBridge 窗口里选应用时，本身就会生成 bundle id 和 `.app/*` 两条匹配规则，配置体验已经足够简单，联动带来的价值抵不上同步、权限和规则冲突这些代价。
