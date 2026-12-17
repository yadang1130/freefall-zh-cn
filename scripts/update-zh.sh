#!/bin/sh
# Run from this clone. Never stash, reset, force-push or modify the local main.
set -eu
cd "$(dirname "$0")/.."
fail() { printf '更新已停止。%s\n' "$*" >&2; exit 1; }
audit() {
    python3 scripts/check_zh.py
    python3 scripts/check_custom_provider.py
    for lang in en zh-Hans; do
        plutil -lint "app/Localization/$lang.lproj/"*.strings
    done
}
mode=${1:-update}
[ "$#" -le 1 ] || fail "仅接受一个选项。"
case "$mode" in
    --check) audit; exit ;;
    --help|-h)
        echo '用法  ./scripts/update-zh.sh [--check | --local | --merge-only]'
        echo '默认拉取官方 upstream/main，合并到中文分支，检查翻译，构建并重启应用。'
        echo '  --check       只检查当前语言包和界面文案'
        echo '  --local       跳过拉取与合并，重新构建、安装和启动'
        echo '  --merge-only  拉取、合并并检查翻译，跳过构建和安装'
        exit ;;
    update|--local|--merge-only) ;;
    *) fail "未知选项。请运行 ./scripts/update-zh.sh --help" ;;
esac
[ "$(git branch --show-current)" = codex/zh-CN ] || fail "请先切换到 codex/zh-CN 分支。"
for operation in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge sequencer; do
    [ ! -e "$(git rev-parse --git-path "$operation")" ] || fail "请先完成正在进行的 Git 操作。"
done
status=$(git status --porcelain --untracked-files=normal)
[ -z "$status" ] || fail "存在未提交的文件，请先用 git status 检查并保存修改。"

if [ "$mode" != --local ]; then
    official_remote=${FREEFALL_OFFICIAL_REMOTE:-upstream}
    if ! git remote get-url "$official_remote" >/dev/null 2>&1; then
        [ "$official_remote" = upstream ] || fail "找不到官方远程仓库 ${official_remote}。"
        git remote add upstream https://github.com/walidboulanouar/freefall.git
    fi
    echo "正在获取官方 main 分支（${official_remote}）…"
    git fetch "$official_remote" main
    upstream=$(git rev-parse --verify "$official_remote/main^{commit}")
    if git merge-base --is-ancestor "$upstream" HEAD; then
        echo '中文分支已包含此版本。'
    else
        # Check the same two commits without changing the index or working tree.
        preview=$(git merge-tree --write-tree HEAD "$upstream") || {
            printf '%s\n' "$preview" >&2
            fail "无法自动合并，工作区和已安装应用保持原样。请检查上面的冲突或 Git 错误，参阅 README.zh-CN.md。"
        }
        preview_tree=$(printf '%s\n' "$preview" | sed -n '1p')
        python3 scripts/check_custom_provider.py --tree "$preview_tree" ||
            fail "上游合并预演改动了自定义 Provider 接入点。工作区和已安装应用保持原样，请先前移植扩展再更新。"
        git merge --no-edit "$upstream" ||
            fail "合并未完成，请用 git status 查看详情。未开始安装。"
    fi
fi

audit
[ "$mode" != --merge-only ] || exit 0
echo '正在使用本地签名构建 Freefall。安装完成后会重启应用。'
make app

app=app/build/Freefall.app
installed=/Applications/Freefall.app
identifier() { /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist"; }
verify() {
    [ "$(identifier "$1")" = ai.freefall.app ] || fail "应用标识不符。"
    codesign --verify --strict --deep "$1"
    for lang in en zh-Hans; do
        for name in Interface InfoPlist; do
            resource="$lang.lproj/$name.strings"
            cmp "app/Localization/$resource" "$1/Contents/Resources/$resource"
        done
    done
}
verify "$app"
[ ! -L "$installed" ] || fail "安装位置是符号链接，未替换。"
if [ -e "$installed" ]; then
    [ "$(identifier "$installed")" = ai.freefall.app ] || fail "安装位置被其他应用占用。"
fi

stage=$(mktemp -d /Applications/.freefall-zh.XXXXXXXX)
# The installer moves the previous app back on failure. Keep the staging
# folder for recovery if the move was interrupted or rollback failed.
cleanup() {
    if [ -e "$stage/previous.app" ]; then
        printf '上个版本保留在 %s/previous.app\n' "$stage" >&2
    else
        rm -rf "$stage"
    fi
}
trap cleanup EXIT
ditto "$app" "$stage/Freefall.app"
verify "$stage/Freefall.app"
echo '正在运行离线演示，验证中文界面和本机后端…'
"$stage/Freefall.app/Contents/MacOS/Freefall" --self-test "$stage/test" -interfaceLanguage zh-Hans >"$stage/test.log" ||
    { cat "$stage/test.log" >&2; fail "离线演示失败，未替换应用。"; }
.venv/bin/python - "$stage/test/result.json" <<'PY'
import json
import sys
from pathlib import Path
result = json.loads(Path(sys.argv[1]).read_text())
if not (result["ok"] and result["interface_language"] == "zh-Hans" and result["settings_label"] == "设置"):
    sys.exit("中文界面验证失败，未替换应用。")
PY

if [ -d "$installed" ]; then
    backups="$HOME/Library/Application Support/Freefall/ChineseBackups"
    mkdir -p "$backups"
    backup=$(mktemp -d "$backups/$(date +%Y%m%d-%H%M%S).XXXXXXXX")
    ditto -c -k --sequesterRsrc --keepParent "$installed" "$backup/Freefall.app.zip"
    echo "旧版应用已备份到 $backup/Freefall.app.zip"
fi
swift scripts/replace_zh.swift "$stage"
echo "已启动双语版 Freefall $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$installed/Contents/Info.plist")。"
