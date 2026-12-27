# OpenList 一键菜单脚本（macOS / Windows）

这是一个支持 **macOS** 与 **Windows** 的 OpenList 一键安装与管理菜单脚本。

安装完成后，只需要在终端输入：

```bash
openlist
```

就可以打开编号菜单，管理 OpenList 的安装、更新、启停、密码、开机自启与日志。

适合不想记命令、换电脑也想一键装好的人使用。

## 功能

macOS 与 Windows 菜单编号和能力保持一致：

- 安装 OpenList（自动识别架构，校验官方 MD5）
- 更新 OpenList（已最新时可强制重装）
- 彻底卸载 OpenList（程序、数据、日志、自启项及脚本本身）
- 查看运行状态
- 一键打开网页控制台
- 密码管理（随机生成 / 手动重置 `admin` 密码）
- 启动 / 停止 / 重启 OpenList
- 设置 / 取消开机自启（无需管理员权限）
- 更新脚本
- 查看日志（最近 50/200 行、打开目录、默认程序打开）

## 一键安装

### macOS

打开「终端（Terminal）」，执行：

```bash
curl -fsSL https://raw.githubusercontent.com/xiyingruyi/openlist/main/install_openlist_mac.sh | zsh
```

### Windows

打开 **PowerShell**（Windows 10/11 自带 Windows PowerShell 5.1 或 PowerShell 7+ 均可，无需管理员权限），执行：

```powershell
irm https://raw.githubusercontent.com/xiyingruyi/openlist/main/install_openlist_win.ps1 | iex
```

运行完成后会自动进入菜单；之后在 **CMD、PowerShell 或 Windows Terminal** 输入：

```text
openlist
```

即可随时打开菜单。

## 使用方法

首次安装：

1. 先执行对应系统的一键安装命令
2. 终端输入 `openlist`（安装完成后会自动打开一次菜单）
3. 在菜单中选择 `1. 安装 OpenList`
4. 安装完成后脚本会自动启动 OpenList
5. 首次启动时脚本会显示默认管理员账号 `admin` 和初始密码
6. 你也可以按提示立刻设置成自己的新密码
7. 再选择 `5. 一键打开网页控制台`

以后日常使用：

1. 打开终端
2. 输入 `openlist`
3. 按菜单编号操作

说明：脚本不提供“刷新全部云盘挂载内容”功能。像夸克网盘这类场景，保存到网盘后的内容通常仍需要到对应网页端刷新或同步，脚本侧调用 OpenList 列目录接口并不能稳定拉取到新保存的内容。

## 脚本会做什么

### macOS（`install_openlist_mac.sh`）

- 菜单脚本安装到 `~/.openlist-manager/openlist-menu.sh`
- 命令入口链接到 `~/.local/bin/openlist`（及 `~/openlist_manager.sh`）
- OpenList 官方程序下载到 `~/.openlist-manager/app/openlist`
- 数据目录使用 `~/Library/Application Support/OpenList/data`
- 日志目录使用 `~/Library/Logs/OpenList`
- 开机自启使用 macOS 的 `LaunchAgents`

### Windows（`install_openlist_win.ps1`）

- 菜单脚本安装到 `%USERPROFILE%\.openlist-manager\openlist-menu.ps1`
- 命令入口生成在 `%USERPROFILE%\.openlist-manager\bin\openlist.cmd` 并加入当前用户 `PATH`
- OpenList 官方程序下载到 `%USERPROFILE%\.openlist-manager\app\openlist.exe`（自动识别 `amd64` / `arm64` / `386`）
- 数据目录使用 `%LOCALAPPDATA%\OpenList\data`
- 日志目录使用 `%LOCALAPPDATA%\OpenList\logs`
- 后台无黑框运行，自动复用 Windows 系统代理下载，支持超过 50MB 自动轮转日志
- 开机自启优先使用用户级「任务计划程序（Task Scheduler）」，受限时自动回退到当前用户登录启动项（`HKCU\...\Run`），全程无需管理员权限

## 卸载

终端输入：

```bash
openlist
```

然后在菜单中选择：

```text
3. 彻底卸载 (程序、数据及本脚本本身)
```

这会删除：

- OpenList 程序
- OpenList 数据
- 日志文件
- 开机自启配置
- `openlist` 命令入口及用户 PATH 项
- 脚本本身

## 说明

两个脚本均使用 OpenList 官方 GitHub Releases 下载源，菜单里的安装、更新、启动、密码重置等能力，都是围绕 OpenList 官方程序命令组织出来的。

## 官方参考

- [OpenList 官方仓库](https://github.com/OpenListTeam/OpenList)
- [OpenList 官方发布页](https://github.com/OpenListTeam/OpenList/releases)
- [OpenList 官方文档](https://doc.openlist.team/)
