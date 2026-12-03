# Dockman

菜单栏里的一小块面板，磨砂玻璃底。分成两页：**状态**和**便签**。状态页后台每秒 ping 你填的地址，同时显示当前 Wi-Fi、公网地址，以及 CPU、内存和磁盘剩余。探测只显示当前情况，不保存历史。便签页可以记下事项和时间，到点弹窗提醒。

A small frosted-glass panel in the menu bar, split into two pages: **状态** and **便签**. The status page pings your addresses once a second, and also shows the current Wi-Fi, public address, CPU, memory, and free disk space. Probes show the current moment only and do not keep history. The notes page stores a task and a time, then pops up a reminder when it is due.

## 安装

需要 macOS 13 或更高版本，Apple 芯片。

1. 打开 `build/Dockman.dmg`。
2. 把 **Dockman** 拖进 **应用程序**。
3. 在启动台里点绿色心跳图标。面板会打开，菜单栏会出现同一个图标。

从启动台打开安装版之前，如果菜单栏里已经有一份正在运行的 Dockman，先在面板里点「退出」。

开机自动启动：面板底部打开 **开机启动**。应用必须放在「应用程序」里，这个开关才会生效。如果系统要求确认，到「系统设置 → 通用 → 登录项」里允许 Dockman。

## 怎么看

标题下面有分页。现在是 **状态** 和 **便签**。面板和到点提醒都是圆角磨砂玻璃。

### 状态

地址列表在下方。每一行左边是地址和当前这一条 ping 结果，右边是往左滚动的心跳线。延迟越高，尖峰越高。大约 14 秒才滚过一整屏。

| 颜色 | 含义 |
| --- | --- |
| 绿色 | 有回复，延迟低于告警值 |
| 红色心跳 | 有回复，但延迟达到或超过告警值 |
| 红色平线 | 丢包或超时 |

默认超过 **200 ms** 算偏高。面板右上角可以按 50 ms 一档调整，范围是 50 到 1000 ms。地址会记住，下次打开还会继续探测。

填 IP 或域名即可，例如 `183.2.172.177`。一行右侧的叉用来删除。

菜单栏图标只反映探测结果：全部正常是绿色，有异常是红色，还在探测或没有地址时是单色。

### Wi-Fi

标题下面第一行是当前连接：名称、信道和频段、信号 dBm，以及强、中、弱。大约 −55 dBm 及以上是强，−70 dBm 及以上是中，再低是弱。每 2 秒刷新。Wi-Fi 关闭或未连接时会直接写出来。

macOS 有时要允许定位才给出 Wi-Fi 名称。信道和信号强度不需要这步。

### 公网地址

下一行是当前出口的公网 IP 和属地。地址来自 [ipinfo.io](https://ipinfo.io)，国家、地区和城市会尽量显示成中文。地址旁边的图标可以把 IP 复制到剪贴板。大约每分钟更新一次，切换网络时也会再查。

### 本机

再下一行是 CPU 占用、内存已用 / 总量，以及启动磁盘剩余空间。每 2 秒更新。CPU 达到 85%、内存用到 90%，或者磁盘剩余不足 20 GB（或不到总容量的 10%）时，对应数字变红。

开机启动开关在这一页底部。

### 便签

写下事项和时间，点添加。列表里显示到点时刻，以及还要多久。右侧的叉可以提前删掉。

到点会弹出磨砂玻璃提醒。可以选择：

- **推迟 5 分钟**（直接按回车也是这个）
- **推迟 30 分钟**
- **关闭**，这条便签就删掉

应用要一直开着，到点才会弹。列表只写到分钟，实际按完整时间触发，秒数沿用你设定时的那一秒。所以显示 14:29 时，可能会在 14:29 这一分钟里稍晚一点才响。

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

Under the title are the pages. Right now those are **状态** and **便签**. The panel and the due reminder are both rounded frosted glass.

### 状态

The address list sits below the status rows. Each row shows the host and the latest ping line on the left, and a trace scrolling left on the right. Higher latency draws a taller spike. One screen of trace takes about 14 seconds.

| Color | Meaning |
| --- | --- |
| Green | A reply arrived below the alert threshold |
| Red heartbeat | A reply arrived at or above the threshold |
| Red flat line | Packet loss or timeout |

The default threshold is **200 ms**. Use the stepper at the top right to change it in 50 ms steps, from 50 to 1000 ms. Addresses are saved and probed again the next time the app opens.

Enter an IP or hostname, such as `183.2.172.177`. The mark on the right removes that row.

The menu-bar icon follows the probes only. It is green when every target is healthy, red when any target is slow or down, and monochrome while it is still probing or the list is empty.

### Wi-Fi

The first row under the title is the current association: name, channel and band, RSSI, and a short grade. About −55 dBm or better is strong, −70 dBm or better is fair, and anything lower is weak. It refreshes about every 2 seconds. A powered-off or disconnected radio is labeled as such.

macOS sometimes needs Location permission before it will reveal the network name. Channel and signal strength do not.

### Public address

The next row is the current public IP and where that address is located. The lookup uses [ipinfo.io](https://ipinfo.io), and the place name is shown in Chinese when the system can resolve it. The icon beside the address copies the IP. It refreshes about once a minute, and again when the network changes.

### This Mac

The row under that is CPU use, memory used out of total, and free space on the startup disk. It refreshes every 2 seconds. The number turns red when CPU reaches 85%, memory reaches 90%, or free disk space drops below 20 GB or below 10% of the disk.

The login-at-startup switch is at the bottom of this page.

### 便签

Enter a task and a time, then add it. The list shows when it is due and how long remains. The mark on the right deletes it early.

When the time arrives, a frosted-glass reminder appears. You can:

- **推迟 5 分钟** (Return does this)
- **推迟 30 分钟**
- **关闭**, which deletes the note

The app has to keep running for the reminder to appear. The list prints the time only to the minute, but the trigger uses the full clock time and keeps the seconds from when you set it. A row that reads 14:29 can therefore fire later in that same minute.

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
