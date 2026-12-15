# Moto FM Radio 系统化模块（KernelSU / APatch · Hybrid Mount）

把 Moto 官方 FM 收音机 `com.motorola.fmplayer` 放进 `/system/priv-app`，补齐
priv-app 白名单、系统特性和默认运行时权限。挂载交给
[meta-hybrid_mount](https://github.com/Hybrid-Mount/meta-hybrid_mount)（`hybrid_mount`）。

模块**不开启全局 `disable_umount`**：其他模块的挂载仍然对普通应用隐藏。
如果 FM 有 `/data/app` 更新包，应用读取真实文件，连单独放行都不需要；
只有 FM 直接跑在 `/system/priv-app` 时，才需要在 KernelSU 应用配置里单独放行。

已在 **moto G100 国行（XT2533-4 / portov / Android 15）** 上验证。

---

## 一、为什么必须覆盖 APK

FM 需要 `CAPTURE_AUDIO_OUTPUT`、`USEFMRADIO` 这类 `signature|privileged` 权限，
而这类权限**只授予 priv-app**。如果系统里没有对应的 priv-app 基座，`/data/app` 里的
普通安装版拿不到这些权限。

所以模块做两件事：

1. 把 APK 覆盖到 `/system/priv-app/FMPlayer/FMPlayer.apk`，提供 priv-app 基座；
2. 补 3 个 XML，授予特权权限、系统特性和默认运行时权限。

模块**不会卸载**你已有的 `/data/app` 版本。它作为系统应用的更新包时，会继承系统基座的
priv-app 身份，权限仍然有效；如果 PackageManager 还没把它登记为更新
（`UPDATED_SYSTEM_APP`），重启后**重新安装一次同签名 APK** 即可。

---

## 二、模块内容

| 内容 | 路径 |
| --- | --- |
| 播放器 APK（提供 priv-app 基座） | `/system/priv-app/FMPlayer/FMPlayer.apk` |
| 特权权限白名单 | `/system/etc/permissions/privapp-permissions-com.motorola.fmplayer.xml` |
| 补系统特性 | `/system/etc/permissions/moto-fmradioservice-feature.xml` |
| 预授予运行时权限 | `/system/etc/default-permissions/moto-fmplayer-default-permissions.xml` |

白名单必须和 APK **同分区**，这里都放在 `/system`，因此天然满足。

模块不含任何 `mount` / `bind`。

---

## 三、可见性：全局隐藏，需要时只放行 FM

Hybrid 的 `disable_umount` 是**全局开关**：一旦打开，该元模块下所有模块的挂载都会对
所有应用可见。本模块不这么做，而是：

1. 把全局配置恢复为 `disable_umount = false`（保持其他模块隐藏）；
2. 保留本模块的 `default_mode = "overlay"` 后端（不逐文件 bind）；
3. 只有在 FM 直接跑 `/system/priv-app` 时，才需要你在 KernelSU 里对 FM 单独关闭
   **Umount modules**；如果 FM 有 `/data/app` 更新包，则不需要。

安装时写入的配置：

```json
{"disable_umount":false,"rules":{"moto_fmplayer_systemizer":{"default_mode":"overlay"}}}
```

### 什么时候需要手动放行

- **`pm path` 指向 `/data/app`**：应用读取的是真实更新文件，不需要放行；
- **`pm path` 指向 `/system/priv-app` 且启动报 `Failed to open APK`**：才需要关闭 Umount modules。

手动放行步骤：

1. 打开 KernelSU 管理器 → 应用配置 / 超级用户；
2. 找到 `com.motorola.fmplayer`；
3. 关闭 **Umount modules**（不同版本文案可能是“卸载模块挂载”）；
4. 重启。

这样只有 FM 能看到模块挂载，其他应用仍然看不到。已经有 `/data/app` 更新包时，
应用读的是真实文件，这一步可以跳过。

> 如果这个全局 `disable_umount` 是你为其他模块特意打开的，刷入本模块会把它改回 `false`；
> 那种情况请刷入后在 Hybrid 里重新按需设置。
>
> 如果设备内核有可用的 VFS provider，也可以把本模块后端改为 `vfs`，完全不产生挂载。

### 推荐的组合

```
/system/priv-app/FMPlayer/FMPlayer.apk   ← 模块提供，负责 priv-app 身份 + 白名单
/data/app/.../base.apk                   ← 系统应用更新包，负责给应用提供可读代码
```

两者同时存在时，权限由系统基座授予，代码从 `/data/app` 读取，**不需要**全局
`disable_umount`，也不需要给 FM 单独放行。

如果 `/data/app` 里还没有更新包，或 `UPDATED_SYSTEM_APP` 为否，重新安装一次同签名 APK：

```sh
su -c 'pm install -r /data/adb/modules/moto_fmplayer_systemizer/system/priv-app/FMPlayer/FMPlayer.apk'
```

也可以直接用系统文件管理器点开模块里的 `FMPlayer.apk` 安装覆盖。

---

## 四、安装

1. 先安装并启用 `hybrid_mount` 元模块，重启一次；
2. 打包：

```bash
./build.sh      # 产物 dist/moto-fmplayer-systemizer-v3.4.3.zip
```

3. 在 KernelSU / APatch 里刷入 zip，重启；
4. 如果 `pm path` 指向 `/system/priv-app` 且启动崩溃，再对 FM 关闭 **Umount modules** 后重启；
   如果 `pm path` 指向 `/data/app`，通常不需要这一步。
5. 打开 FM 验证。

安装脚本会：

- 拒绝在**没有活动 hybrid_mount** 的环境下安装；
- 不会卸载你已有的 `/data/app` 版本；
- 把全局 `disable_umount` 恢复为 `false`，并保留本模块 overlay 后端。

---

## 五、检查与排查

模块列表的“操作”按钮会显示 FM 的包路径、是否在 priv-app、特权权限、白名单位置、
系统特性，以及全局 `disable_umount` 当前状态，并提示 FM 的单独放行方式。

```bash
adb push tools/diag.sh /data/local/tmp/ && adb shell su -c "sh /data/local/tmp/diag.sh"
```

| 现象 | 处理 |
| --- | --- |
| 一启动就崩（`Failed to open APK` / `DexPathList[[]]`） | 若 `pm path` 是 `/system/priv-app`：对 FM 关闭 **Umount modules**，或重新安装一次 APK 生成 `/data/app` 更新包 |
| `pm path` 指向 `/data/app` | 正常，通常是系统应用更新；`dumpsys package \| grep UPDATED_SYSTEM_APP` 可确认 |
| `CAPTURE_AUDIO_OUTPUT` / `USEFMRADIO` 未授予 | 确认系统里有 priv-app 基座且白名单已挂载；`/data/app` 更新会继承基座的 priv-app 身份 |
| 模块内容完全没出现 | 没有元模块，或元模块没扫描到本模块（目录名须等于 `module.prop` 的 `id`） |
| 提示“FM 服务不可用” | `pm path com.motorola.android.fmradio` 为空，缺服务层 |
| 能搜台但没声音 | 插耳机（当天线）；确认 `CAPTURE_AUDIO_OUTPUT` granted |
| 桌面没图标 | `pm enable com.motorola.fmplayer` |
| 春秋检测器报“挂载间隙” | 保持 Hybrid 后端为 `overlay`/`vfs`；不要开全局 `disable_umount`；检查其他模块是否用 magic |

---

## 六、目录结构

```
module/
├─ module.prop
├─ customize.sh          # 安装检查、恢复全局隐藏（不卸载已有安装）
├─ meta-config.sh        # 写 disable_umount=false + 本模块 overlay 规则
├─ action.sh             # “操作”按钮：只读检查与提示
└─ system/
   ├─ priv-app/FMPlayer/FMPlayer.apk
   └─ etc/{permissions,default-permissions}/*.xml
build.sh                 # 打包
tools/diag.sh            # 手动诊断
```

> 不要重签 APK：会破坏 `MotoFMServiceSecurity` 对客户端证书的校验。
