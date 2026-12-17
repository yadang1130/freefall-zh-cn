# Freefall 简体中文版（macOS）

这个本地分支 `codex/zh-CN` 保留了英文界面。首次打开默认为简体中文。在引导页顶部或「设置 → 通用 → 界面语言」选择语言，点击「重启生效」。如果有任务正在执行，请先完成或停止任务。

界面语言和语音识别语言可分别设置。中文界面会在尚未保存语音语言时优先使用中文，已有的语音设置会保留。需要本地语音识别时，可在「设置 → 语音」选择支持中文的 Whisper Small。安装双语版不会自动下载语音模型，也不会自动配置密钥或授予系统权限。

模型回复、第三方错误、历史任务原文、命令行和部分后端消息仍可能显示英文。演示中的 `scroll down` 是本地解析器识别的指令。macOS 系统弹窗使用系统决定的语言。

## 日常更新

先结束正在进行的任务，然后在终端运行以下命令。

```sh
cd ~/freefall-zh-cn
./scripts/update-zh.sh
```

应用内的官方安装包会替换双语版。若看到安装提示，选择「稍后」并使用上面的命令。已经装回官方版时，也可以用 `./scripts/update-zh.sh --local` 重新安装双语版。

- 脚本检查当前分支和未提交的改动，获取官方 `upstream/main`，预演合并，成功后将上游代码合入中文分支。本地 `main` 不变，不会推送代码。首次使用时会自动添加官方远程仓库。
- 脚本检查语言包和常见界面文案，用项目的 `make app` 构建，验证签名和打包资源，并运行不点击、不输入的离线演示。
- 验证通过后，旧版应用会备份至 `~/Library/Application Support/Freefall/ChineseBackups/` 下的独立目录。脚本会请求当前应用正常退出，替换并启动 `/Applications/Freefall.app`。应用没有正常退出时不会强制结束进程。
- 源码版依赖这个目录内的 Python 环境 `.venv`。请保留项目目录。构建可能联网安装依赖。应用备份只包含应用包，源码、Python 环境和个人配置单独保存。即使安装停止，已经完成的 Git 合并或依赖更新仍然保留。

| 命令 | 用途 |
| --- | --- |
| `./scripts/update-zh.sh --check` | 仅检查本地语言包和常见界面文案，不拉取或安装 |
| `./scripts/update-zh.sh --merge-only` | 获取并合并上游代码，检查文案，跳过构建和安装 |
| `./scripts/update-zh.sh --local` | 用当前分支构建、安装并启动，跳过 Git 拉取和合并 |

## 遇到更新问题

**未提交的修改**　运行 `git status` 查看文件。先保存自己的修改，确认使用 `codex/zh-CN` 分支再更新。

**合并冲突**　预演使用 `git merge-tree --write-tree`。预演失败不会改动工作区和已安装的应用。查看输出中的文件名，熟悉 Git 时可以在中文分支执行 `git merge origin/main`，逐个解决冲突并提交。需要取消正在进行的手动合并时使用 `git merge --abort`。解决后重新运行更新命令。

**语言包提示**　脚本会标记缺失的 `ffText` 文案以及常见的 SwiftUI 和 AppKit 英文标签。新文案可以先显示英文，动态拼接和第三方消息需要人工检查。两个语言包的键不一致、重复键、空值、占位符或格式错误会阻止安装。维护译文时同步编辑以下文件，保留 `{0}`、`{1}` 和数字格式说明符。

- [英文界面](app/Localization/en.lproj/Interface.strings)
- [简体中文界面](app/Localization/zh-Hans.lproj/Interface.strings)
- [英文权限说明](app/Localization/en.lproj/InfoPlist.strings)
- [中文权限说明](app/Localization/zh-Hans.lproj/InfoPlist.strings)

**恢复应用**　新应用启动失败且进程已退出时，脚本会尝试放回原应用。需要手动恢复时，退出 Freefall，解压上次的 `Freefall.app.zip`，把解压后的应用放回「应用程序」。如遇版本不兼容，请同时检查对应的源码与 Python 环境。
