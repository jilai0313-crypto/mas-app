# Mas 云端自动编译 & 手机直装配置指南（3 分钟上手）

配置好之后，**彻底告别 Windows CMD、Kali 虚拟机、`scp` 和 `dpkg`**——以后改完代码传到 GitHub，1 分钟后直接在手机 **Sileo** 里点「更新」，或者发网页链接给朋友点一下直接下载 `.tipa` / `.deb`。

---

## 第 1 步：新建一个 GitHub 仓库
1. 登录 [GitHub](https://github.com) → 点右上角 `+` → **New repository**。
2. 仓库名随便起（比如 `mas-repo`），建议选 **Public**（免费无限使用 macOS 云编译和 GitHub Pages）。
3. 点 **Create repository**。

## 第 2 步：上传本压缩包解压后的全部文件
把解压后的整个文件夹（包含 `.github/`、`SysLocSim/`、`scripts/`、`web/`）推送到刚建好的仓库主分支 `main`：

```bash
git init
git add .
git commit -m "init Mas v3.3.0 cloud build repo"
git branch -M main
git remote add origin https://github.com/<你的GitHub用户名>/<你的仓库名>.git
git push -u origin main
```

（如果不熟悉 git，也可以用 GitHub Desktop 直接把文件夹拖进去点 Publish。）

## 第 3 步：开启 GitHub Pages（只需做一次）
1. 进入你的仓库页面 → 点顶部 **Settings** → 左侧 **Pages**。
2. 在 **Build and deployment → Source** 下拉框中，选择 **GitHub Actions**。
3. 切回顶部 **Actions** 标签页，如果刚才第一次跑还没部署，点左侧 **Build & Publish Mas** → 右侧 **Run workflow** 手动触发一次，等待约 1~2 分钟变绿即可。

## 第 4 步：手机直接下载安装（像 App Store 一样）
部署完成后，你的专属下载页和 Sileo 源地址就是：

`https://<你的GitHub用户名>.github.io/<你的仓库名>/`

- **你自己的 iPhone XR（无根越狱）**：用 Safari 打开上面网址 → 点 **「一键添加到 Sileo 源」** → 在 Sileo 搜索 **Mas** 安装。以后每次有新版本，打开 Sileo 刷新直接点「更新」。
- **朋友的巨魔设备（未越狱 TrollStore）**：直接把网址发给对方，点 **「下载巨魔 .tipa」** 即可导入 TrollStore 永久安装。
