# Sileo Liquid Glass · RootHide

基于 [roothide/Sileo-roothide](https://github.com/roothide/Sileo-roothide/tree/36f1e2ffbe18e0e82ff48e412ee4322b6e3225c5) 的 Sileo 液态玻璃界面修改版。最低支持 iOS 15，iOS 26 及以上使用系统玻璃材质，旧系统使用模拟效果。底栏、导航栏、搜索框和软件包操作按钮均已适配。

## 安装

从 [Releases](https://github.com/5hux1n/Sileo-LiquidGlass-RootHide/releases/latest) 下载与你的越狱环境对应的 DEB，在包管理器中打开并安装。液态玻璃版使用独立包名 `im.mjh.sileo`，与官方版分开检查更新。从旧包名 `org.coolstar.sileo` 切换时，需手动安装一次新版。此版本内置 `https://apt.mjh.im/`，安装时自动注册，Sileo 的删除操作会保留这个源。

| 环境 | DEB 架构 | 当前版本 |
| --- | --- | --- |
| RootHide | `iphoneos-arm64e` | `2.5.1+18` |

Rootless 和 Rootful 用户请使用[另一份上游对应的仓库](https://github.com/5hux1n/Sileo-LiquidGlass)。

## 从源码构建

在 macOS 上使用含 iOS 26 或更新 SDK 的 Xcode，并安装 `ldid` 和 `dpkg`。在仓库根目录运行以下命令，安装包会生成在 `packages/`。

```sh
COPYFILE_DISABLE=1 make package SILEO_PLATFORM=iphoneos-arm64e
```

## 来源与许可

This product includes software developed by the Sileo Team.

[Sileo 源码许可证](LICENSE) · [玻璃边缘与阴影素材许可证](Sileo/LiquidGlassArtwork-LICENSE.txt)
