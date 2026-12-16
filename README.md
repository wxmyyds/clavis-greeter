# clavis-greeter

一个**自带界面资源的 greetd 图形登录程序**，在独立的 niri 会话里显示 Clavis 风格的锁屏界面。

> 界面改自 [Clavis Shell](https://github.com/wxmyyds/quickshell) 的默认锁屏，遵循 **GPL-3.0-only**；
> 内置字体分别遵循 OFL-1.1 与 Apache-2.0。详见 [licenses/README.md](licenses/README.md)。

## 运行时不需要桌面 Shell

程序是单个 C++/Qt Quick 可执行文件：

- 锁屏组件、字体、图标和默认背景都编译进可执行文件（Qt 资源系统）。
- 自定义头像和壁纸放在可执行文件旁的 `images/`，不存在时使用首字母头像和纯色背景，并打印警告。
- 认证后端与界面在同一个可执行文件中；`--backend` 参数以子进程方式运行原来的 JSON 行协议后端。
- 不导入 `qs.*` QML 模块，不读取 `/etc/xdg/quickshell`，也不链接 Clavis/Quickshell 库。
  安装 `clavis-shell` 与否都不影响编译和运行。

```
greetd ──▶ clavis-greeter-session
             └─▶ niri -c login.kdl -- clavis-greeter --window
                   └─▶ clavis-greeter (QML 登录界面)
                         └─▶ clavis-greeter --backend ──▶ greetd IPC / PAM
```

## 构建

```bash
./build.sh                 # 输出到 ./build/
./build.sh /tmp/greeter-build
```

依赖：`qt6-base`、`qt6-declarative`、`qt6-imageformats`、C++17 编译器。测试额外使用
`python`，可选 `bubblewrap`（隔离验证）和 `weston`（无头 Wayland 验证）。

## 安装与配置

```bash
makepkg -sif                     # 通过 pacman 安装，从不以 root 编译
sudo clavis-greeter-setup <user> # 配置 greetd、greeter 账户和可选 PAM 钩子
```

`install-local.sh` 现在只是 `makepkg -sif` 的封装。升级旧版安装时，旧的手工安装文件没有
pacman 归属，需要先删除或用 `--overwrite` 安装。

## 自检

```bash
tests/check.sh build/clavis-greeter            # 渲染帧 + 后端协议
tests/check-isolated.sh build/clavis-greeter   # 隐藏桌面 Shell 后渲染
tests/check-isolated.sh --rebuild <binary>     # 在隐藏桌面 Shell 的视图内重新编译
```

启动失败会输出明确错误并退出：缺少 `GREETD_SOCK`、内嵌资源缺失、后端异常退出或 30 秒内
没有首帧时，会话脚本会结束登录用 niri 并把控制权交回 greetd。紧急文字控制台在 tty2；
`clavis-greeter-rollback` 可恢复 agreety 文字登录。

## 自动构建与发布

- `build` 工作流在推送、PR 或手动运行时，在 Arch 容器中先移除桌面 Shell（模拟被改名），
  再编译、运行测试、打包并做安装后的隔离渲染测试。产物为
  `clavis-greeter-*.pkg.tar.zst`、`clavis-greeter.SRCINFO`、`SHA256SUMS`。
- `release` 工作流在推送 `v*` 标签时（或手动指定已有标签）复用构建工作流，校验 SHA256
  后发布到 GitHub Releases。标签必须与 `PKGBUILD` 的 `pkgver` 一致（`v2.0.0`）。
