# cos-esim 临时 root 兼容版（ColorOS eUICC）

**[English](README.md)**

一个 KernelSU 模块，为运行 **ColorOS 16** 的 **一加 13T 国行（PKX110）** 恢复**原生 eSIM
管理入口**和 **Google LPA**，面向插在实体 SIM2 卡槽里的**可插拔 eUICC
卡**（eSTK.me / 5ber / 9eSIM）。

它是 **Danel 的 cos-esim** 加上**临时 root** 所需的改动。临时 root 指 KernelSU
在内核启动之后才加载、真实重启即丢失 root 的环境。它是
[oxygenos-euicc-restore](https://github.com/onlymykazari/oxygenos-euicc-restore)
的 ColorOS 姊妹版。

> ## ⚠️ 专为临时 root 适配
>
> - **不要重启设备来生效**，那样会丢失 root。请用 **soft reboot**。
> - 原版 cos-esim 在临时 root 下完全不起作用：它的安装器让你重启，而它依赖的两件事
>   不重启就不会发生。
> - 有一步必须手动做，无法自动化：让 `com.google.android.euicc` 免于模块卸载，
>   **每台设备只需一次**。

## 原版 cos-esim 在临时 root 下为什么不生效

1. **Google LPA 崩溃循环。** KernelSU 的内核 umount 会把模块挂载从所有普通 app
   进程里卸掉，于是 `com.google.android.euicc` 打不开自己的 APK，每次启动都崩，
   所有 eSIM 页面随之报错。这一点并非临时 root 特有，任何会对 app 卸载模块的
   root 方案都会遇到。
2. **设置入口一直不出现。** `ro.vendor.oplus.esim.support` 是入口的开关
   （`EuiccDemand.getEsimDisplayType`）。正常情况下 Oplus eSIM HAL 会在开机时根据
   `ro.vendor.oplus.radio.esim.feature` 发布它。临时 root 下 HAL 不运行，所以没人设置。
3. **HAL 从未被加载。** `initrc/esim@1.0-service.rc` 只会在真实开机时被 init
   导入。即使手动启动，HAL 也注册不上：`servicemanager` 从真实开机起一直在跑，
   在模块挂载之前就缓存了 VINTF manifest。这一条无所谓：HAL 管的是内置 eUICC
   的供电和 GPIO 切换，插在 SIM2 的可插拔 eUICC 用不到。

## 本版本的改动

| 文件 | 改动 |
| --- | --- |
| `system.prop` | 新增 `ro.vendor.oplus.esim.support=2`，即设置入口的开关。它就是 HAL 会从既有的 `ro.vendor.oplus.radio.esim.feature=2` 推导出的值。 |
| `common/install.sh` | 不再提示“需要重启”，改为打印 soft reboot 和放行的步骤。 |
| `action.sh` | 新增。状态检查，接在模块的 **操作（Action）** 按钮上。 |
| `scripts/build.py` | 新增。校验目录并打包。替代 `validate.sh`，后者断言的是过时的模块 id，还依赖作者本地的夹具。 |

HAL 二进制、`EuiccGoogle.apk`、权限 XML 和 VINTF manifest 与**上游 cos-esim
v1.1.0 逐字节相同**。Oplus 特性 XML 镜像仍在安装时从设备上的实际文件生成。

## 安装

**临时 root**

1. 在 KernelSU 管理器里刷入 [Releases](../../releases) 中的
   `cos-esim-v1.2.0.zip`，或执行 `su -c 'ksud module install <zip>'`。
2. **soft reboot。** 不要重启设备。
3. KernelSU 管理器 → **应用配置文件** → `com.google.android.euicc` → 关闭
   **「卸载模块文件」**。该列表可能默认隐藏系统应用，需要先打开“显示系统应用”。
   这一步**每台设备只需做一次**：它保存在 `/data` 上的 KernelSU allowlist
   里。
4. KernelSU 管理器 → 模块 → **操作**，或执行
   `su -c 'ksud module action coloros_euicc_restore'`，应显示 `8 passed, 0 failed`。

**普通 root**（开机即有 KernelSU）：照常重启即可。第 3 步仍然要做，因为内核
umount 并非临时 root 特有。

**临时 root 下每次真实重启之后：** 照常重新 root，然后 soft reboot。按理不需要
别的了，因为第 3 步保存在 `/data` 上。这个完整循环尚未实际验证，见“未测试”。

## 实测情况

**2026-12-12 由机主测试。** 一加 13T（PKX110），ColorOS 16
`PKX110_16.0.10.500(CN01)`，Android 16，Bootloader 已锁，KernelSU 开机后加载
（ksud 3.3.1，uapi 6，`kernel_umount` 开启），metamodule 为 Hybrid Mount 6.2.6，
SIM2 插可插拔 eUICC。

- 设置里出现 eSIM 入口。
- 在原生界面里**启用**和**停用** profile 可用。
- 状态检查显示 `8 passed, 0 failed`。

这些测试是在上游 v1.1.0 加上本版本固化的两处修复（卸载放行、
`ro.vendor.oplus.esim.support=2`）的状态下做的。v1.2.0 是之后才安装的，文件
内容相同，但还没在那台设备上经历过 soft reboot。

**未测试**

- 删除 profile。
- 添加或下载 profile：测试用的卡已满。
- v1.2.0 经过 soft reboot 之后的表现，以及完整走一遍“真实重启 → 重新 root →
  soft reboot”。模块文件、放行配置和入口开关属性都是持久的，理应自动恢复，
  但尚未实际验证。

## 临时 root 下始终不工作的部分

Oplus eSIM HAL（`vendor.oplus.hardware.esim.IOplusEsim/default`）不会运行：
没有经由服务的 `getEsimGpio()` 伪造，也没有 `setEsimGpio`、`setUimPower`、
`setHotswap`。它们只用于内置 eUICC。对可插拔 eUICC 来说，profile 管理走的是
AOSP 的 `EuiccConnector` → LPA 路径，也就是这里能用的部分。

## ⚠️ 不要动 eSIM 总开关

这条沿用自 OxygenOS 移植版，在那里实测过：设置里的 eSIM 总开关会把 SIM2 切到
**内置** eUICC，而它在国行硬件上是坏的。它会翻转 GPIO 并给你正在用的 SIM2
断电。这个开关在本版本上没有测过。不要碰。

## 排错

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 所有 eSIM 页面报错，logcat 里有 `Unable to open '/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk'`。 | `com.google.android.euicc` 仍被卸载模块。 | 做安装第 3 步。 |
| 设置里没有 eSIM 入口，`getprop ro.vendor.oplus.esim.support` 为空。 | `system.prop` 还没生效。 | 确认模块已启用，然后 soft reboot。 |
| 安装器在 `Cannot patch Oplus feature XML` 处中止。 | ROM 的 `com.oplus.oplus-feature.xml` 结构变了。 | 请带上系统版本号反馈。 |

常用命令：

```sh
su -c 'ksud module action coloros_euicc_restore'
getprop ro.vendor.oplus.esim.support          # 2
pm has-feature android.hardware.telephony.euicc
```

## 仓库结构

```
module/            可安装的 KernelSU 模块目录，打包后即为 zip 根目录
scripts/build.py   校验目录并构建 dist/cos-esim-v<版本>.zip
```

## 致谢

- **Danel**：cos-esim，原版 ColorOS 模块。其二进制和补丁集原样复用。
- **kinginu**：[oneplus13t-esim](https://github.com/kinginu/oneplus13t-esim)，
  SN220U 硬件分析和可插拔 eUICC 文档。
- 临时 root 适配：**onlymykazari**。

## 免责声明

本模块包含 Google 的 `EuiccGoogle.apk` 和一份打过补丁的 OPLUS 专有 HAL
二进制。仅供在自有设备上个人使用。不提供任何担保。如果 SIM2 失效，请停用模块并
soft reboot。
