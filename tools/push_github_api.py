#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
通过 GitHub Git Data API 把本工程推送到指定仓库（不依赖 git 可执行文件 / 直连 github.com）。

用法（PowerShell）：
  $env:GH_TOKEN="你的token"
  python tools/push_github_api.py
可选环境变量：
  GH_REPO   默认 BieLiWoTaiJin/HYRZOLJB-IOS
  GH_BRANCH 默认 main
  GH_API    默认 https://api.github.com

注意：token 只从环境变量读取，不会写入任何文件。
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request

sys.stdout.reconfigure(encoding="utf-8")

TOKEN = os.environ.get("GH_TOKEN", "").strip()
REPO = os.environ.get("GH_REPO", "BieLiWoTaiJin/HYRZOLJB-IOS").strip()
BRANCH = os.environ.get("GH_BRANCH", "main").strip()
API = os.environ.get("GH_API", "https://api.github.com").rstrip("/")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

IGNORE_DIRS = {".git", "build", "build-host", "__pycache__", ".idea", ".vscode", ".gradle"}
IGNORE_FILE_SUFFIX = (".pyc", ".DS_Store", ".o", ".dylib")
IGNORE_FILE_NAMES = {"Thumbs.db"}


def log(msg):
    print(msg, flush=True)


def api(method, path, body=None, retry=4):
    url = path if path.startswith("http") else f"{API}{path}"
    data = None
    headers = {
        "Authorization": f"Bearer {TOKEN}",
        "Accept": "application/vnd.github+json",
        "User-Agent": "lc2-push-script",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"

    last_err = None
    for attempt in range(retry):
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read()
                return json.loads(raw.decode("utf-8")) if raw else {}
        except urllib.error.HTTPError as e:
            text = e.read().decode("utf-8", "replace")
            # 5xx / 429 重试；其余直接抛出由上层处理。
            if e.code >= 500 or e.code == 429:
                last_err = f"HTTP {e.code}: {text[:300]}"
                log(f"  重试 {attempt + 1}/{retry}（{last_err}）")
                time.sleep(2 + attempt * 2)
                continue
            raise RuntimeError(f"GitHub API {method} {path} -> {e.code}: {text[:800]}")
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            last_err = repr(e)
            log(f"  网络重试 {attempt + 1}/{retry}（{last_err}）")
            time.sleep(2 + attempt * 2)
    raise RuntimeError(f"网络错误，已重试 {retry} 次：{last_err}")


def collect_files(include_workflows=True):
    files = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in IGNORE_DIRS]
        for fn in filenames:
            if fn in IGNORE_FILE_NAMES or fn.endswith(IGNORE_FILE_SUFFIX):
                continue
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
            if not include_workflows and rel.startswith(".github/workflows/"):
                continue
            files.append((rel, full))
    files.sort()
    return files


def push(files, commit_message):
    log(f"[1/5] 校验仓库访问：{REPO}")
    repo_info = api("GET", f"/repos/{REPO}")
    log(f"  仓库：{repo_info.get('full_name')}，默认分支：{repo_info.get('default_branch')}")

    log(f"[2/5] 读取分支 {BRANCH}")
    parent_sha = None
    base_tree = None
    try:
        ref = api("GET", f"/repos/{REPO}/git/ref/heads/{BRANCH}")
        parent_sha = ref["object"]["sha"]
        commit = api("GET", f"/repos/{REPO}/git/commits/{parent_sha}")
        base_tree = commit["tree"]["sha"]
        log(f"  已有提交 {parent_sha[:10]}，在其之上追加")
    except RuntimeError as e:
        if "404" in str(e):
            log("  分支不存在（空仓库或新分支），将创建初始提交")
        else:
            raise

    log(f"[3/5] 上传 {len(files)} 个文件为 blobs")
    tree_items = []
    for rel, full in files:
        with open(full, "rb") as f:
            content = f.read()
        blob = api("POST", f"/repos/{REPO}/git/blobs", {
            "content": base64.b64encode(content).decode("ascii"),
            "encoding": "base64",
        })
        tree_items.append({
            "path": rel,
            "mode": "100644",
            "type": "blob",
            "sha": blob["sha"],
        })
        log(f"  blob {rel} ({len(content)} B)")

    # 远端存在但本地已删除的文件：tree API 中置 sha=null 删除，保证远端树与本地一致。
    if base_tree:
        local_paths = {rel for rel, _ in files}
        remote = api("GET", f"/repos/{REPO}/git/trees/{base_tree}?recursive=1")
        for item in remote.get("tree", []):
            if item.get("type") != "blob":
                continue
            p = item["path"]
            if p not in local_paths:
                tree_items.append({"path": p, "mode": "100644", "type": "blob", "sha": None})
                log(f"  delete {p}")

    log("[4/5] 创建 tree / commit")
    tree_body = {"tree": tree_items}
    if base_tree:
        tree_body["base_tree"] = base_tree
    tree = api("POST", f"/repos/{REPO}/git/trees", tree_body)

    commit_body = {
        "message": commit_message,
        "tree": tree["sha"],
    }
    if parent_sha:
        commit_body["parents"] = [parent_sha]
    commit = api("POST", f"/repos/{REPO}/git/commits", commit_body)
    new_sha = commit["sha"]
    log(f"  commit {new_sha[:10]}")

    log("[5/5] 更新分支引用")
    if parent_sha:
        api("PATCH", f"/repos/{REPO}/git/refs/heads/{BRANCH}", {"sha": new_sha, "force": False})
    else:
        api("POST", f"/repos/{REPO}/git/refs", {
            "ref": f"refs/heads/{BRANCH}",
            "sha": new_sha,
        })
    return new_sha


def main():
    if not TOKEN:
        log("错误：未设置 GH_TOKEN 环境变量。")
        sys.exit(2)

    files = collect_files(include_workflows=True)
    message = "LC2Click v1: 顺序动作连点器 dylib（坐标点击/识图点击/等待 + 悬浮窗配置 UI）"

    try:
        sha = push(files, message)
    except RuntimeError as e:
        msg = str(e)
        if "workflow" in msg.lower() and ".github/workflows" in msg:
            log("!! token 没有 Workflows 写权限，改为推送除 CI workflow 外的全部文件。")
            log("   稍后可在 GitHub 网页手动添加 .github/workflows/build.yml。")
            files = collect_files(include_workflows=False)
            sha = push(files, message + "（不含 CI workflow）")
        else:
            raise

    log("")
    log("================ 推送成功 ================")
    log(f"提交：{sha}")
    log(f"代码：https://github.com/{REPO}/tree/{BRANCH}")
    log(f"Actions：https://github.com/{REPO}/actions")
    log("CI 构建完成后，在该次运行的 Artifacts 下载 LC2Click-dylib。")


if __name__ == "__main__":
    main()
