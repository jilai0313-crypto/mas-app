# Mas (SysLocSim v3.1.0) — iOS Rootless 系统级定位与多圈有机变异模拟工具

基于 Apple 原生 `CLSimulationManager` 实现的 **零进程注入** 系统级定位与拟真轨迹工具，专为 **iOS 15–17 Rootless 越狱** 与 **Kali Linux Theos** 交叉编译环境设计。

## v3.1.0 核心升级（Gemini 极光视觉 + 高帧率丝滑引擎）

1. **Gemini 现代极光毛玻璃美学（`GeminiUIKit`）**
   - 全新 `GeminiGlassView` 硬件加速毛玻璃悬浮卡片（自动缓存 `shadowPath`，消除拖拽与展开动画时的离屏阴影卡顿），全自动适配浅色/深色模式。
   - 标志性 Gemini 极光渐变主按钮（蓝 → 靛 → 紫，跑步态丝滑过渡至暖橙 → 玫红），附带弹性按压缩放反馈。
   - 自研 `GeminiSegmentedPill` 弹簧滑块分段胶囊（替代传统 `UISegmentedControl`），配合原生 SF Symbols 图标与 `GeminiSparkleBadge` 呼吸状态光点。
   - `GeminiProgressBar` 纯 GPU 图层渐变进度条，彻底告别每秒拆建 Auto Layout 约束的抖动。
2. **地图渲染与手势流畅度全面重构（`FastTileMapView`）**
   - 真正实现 `CADisplayLink` 缓动相机动画（定位跳转、双击放大、路线自适应全部丝滑过渡）与 **双指焦点锚定缩放**。
   - 帧率无关 `dt` 指数阻尼惯性滑行 + 瓦片 `UIImageView` 复用池 + 后台 `preparingForDisplay` 图像预解码 + 0.14s 柔和淡入。
   - 矢量轨迹投影改为单帧预计算中心点 + 亚像素抽稀，并新增合批更新接口，跑步模拟时重绘开销降低约 75%；面板收起/展开不再触发地图误重绘。
3. **细节体验打磨**
   - 预热触觉反馈引擎（轻/中/选择三档零延迟），顶部实时坐标 HUD 支持 15Hz 节流刷新与点击一键复制坐标。
   - 完整保留 v3.0.0 全部 50 圈不重样拟真变道、随机起点、预定位、双层轨迹、GPX 导入与全配置持久化能力。

## Kali Linux 一键编译与注入手机

```bash
unzip -o SysLocSim_Rootless_Theos_v3.1.zip
cd SysLocSim
chmod +x layout/DEBIAN/postinst layout/DEBIAN/postrm
make clean && make package
DEB=$(ls -t packages/com.research.syslocsim_*.deb | head -n 1)
scp "$DEB" mobile@172.20.10.4:/var/mobile/syslocsim.deb
ssh -t mobile@172.20.10.4 "sudo /var/jb/usr/bin/dpkg -i /var/mobile/syslocsim.deb && rm -f /var/mobile/syslocsim.deb"
```
