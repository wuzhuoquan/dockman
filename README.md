# Dockman

菜单栏里的网络心跳。后台每秒 ping 你填的地址，只显示当前延迟或丢包，不保存历史。

A menu-bar network heartbeat. It pings your addresses once a second and shows the current latency or packet loss. It does not keep history.

## 安装

需要 macOS 13 或更高版本，Apple 芯片。

1. 打开 `build/Dockman.dmg`。
2. 把 **Dockman** 拖进 **应用程序**。
3. 在启动台里点绿色心跳图标。面板会打开，菜单栏会出现同一个图标。

从启动台打开安装版之前，如果菜单栏里已经有一份正在运行的 Dockman，先在面板里点「退出」。

开机自动启动：面板底部打开 **开机启动**。应用必须放在「应用程序」里，这个开关才会生效。如果系统要求确认，到「系统设置 → 通用 → 登录项」里允许 Dockman。

## 怎么看

左边是地址和当前这一条 ping 结果，右边是往左滚动的心跳线。

| 颜色 | 含义 |
| --- | --- |
| 绿色 | 有回复，延迟低于告警值 |
| 红色心跳 | 有回复，但延迟达到或超过告警值 |
| 红色平线 | 丢包或超时 |

默认超过 **200 ms** 算偏高。面板右上角可以按 50 ms 一档调整，范围是 50 到 1000 ms。地址会记住，下次打开还会继续探测。

填 IP 或域名即可，例如 `183.2.172.177`。一行右侧的叉用来删除。

菜单栏图标：全部正常是绿色，有异常是红色，还在探测或没有地址时是单色。

## 从源码构建

需要 Xcode 命令行工具。在项目目录执行：

```bash
./build.sh
```

脚本会生成：

- `build/Dockman.app`
- `build/Dockman.dmg`

直接运行未安装的副本：

```bash
open build/Dockman.app
```

这份副本不在「应用程序」里，开机启动开关不会生效。

---

## Install

Requires macOS 13 or later on Apple silicon.

1. Open `build/Dockman.dmg`.
2. Drag **Dockman** into **Applications**.
3. Open the green heartbeat icon in Launchpad. The panel opens, and the same icon appears in the menu bar.

If a copy is already running in the menu bar, choose **退出** in its panel before opening the installed app.

To start at login, turn on **开机启动** at the bottom of the panel. The app must live in Applications. If macOS asks for approval, allow Dockman in **System Settings → General → Login Items**.

## Reading the panel

The address and the latest ping line are on the left. A trace scrolls left on the right.

| Color | Meaning |
| --- | --- |
| Green | A reply arrived below the alert threshold |
| Red heartbeat | A reply arrived at or above the threshold |
| Red flat line | Packet loss or timeout |

The default threshold is **200 ms**. Use the stepper at the top right to change it in 50 ms steps, from 50 to 1000 ms. Addresses are saved and probed again the next time the app opens.

Enter an IP or hostname, such as `183.2.172.177`. The mark on the right removes that row.

The menu-bar icon is green when every target is healthy, red when any target is slow or down, and monochrome while it is still probing or the list is empty.

## Build from source

Xcode command-line tools are required. From the project directory:

```bash
./build.sh
```

This writes:

- `build/Dockman.app`
- `build/Dockman.dmg`

Run the unpacked copy with:

```bash
open build/Dockman.app
```

Launch-at-login only works after the app is in Applications.
