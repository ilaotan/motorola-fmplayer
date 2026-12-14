# Moto FM Radio 系统化模块（KernelSU / APatch · hybrid_mount 版）

把 Moto 官方 FM 收音机 `com.motorola.fmplayer` 放进系统并授予特权权限。
已在 **moto G100 国行（XT2533-4 / portov / Android 15）** 上验证。

本版本不再自己挂载、也不覆盖文件：模块只提供 `/system` 内容，**挂载全部交给 hybrid_mount**：

- [meta-hybrid_mount](https://github.com/Hybrid-Mount/meta-hybrid_mount)（`hybrid_mount`）

---

## 一、这个 APK 需要什么

反编译核对（02.05.0059，targetSdk 34），它要跑起来需要六件事：

1. **必须在 priv-app**：`CAPTURE_AUDIO_OUTPUT`（signature|privileged）只给 priv-app。
2. **必须写特权权限白名单**：`ro.control_privapp_permissions=enforce` 下缺白名单就不授权。
3. **它自己没有 FM 硬件通路**：`FMUtils.isFMServiceAvailable()` 要求能 resolve
   `com.motorola.android.fmradio.FMRADIO_SERVICE`，且 `hasSystemFeature("com.motorola.software.fmradioservice")` 为 true。
   本机服务在 `/system_ext/app/FMRadioService`，只是**特性声明被裁掉了**，模块补上。
4. **绑定服务要 `com.motorola.android.permission.USEFMRADIO`**：普通安装拿不到，只能靠 priv-app + 白名单。
5. **`uses-library com.motorola.motosignature`（required=true）**：本机 `/system/framework/com.motorola.motosignature.jar` 存在。
6. 硬件前提：FM 芯片 + 有线耳机天线。

### 为什么以前要往 /data/app 装一份

KernelSU 默认对普通应用执行 `kernel_umount`（“卸载模块挂载”），模块挂载只留在
system_server / root 的命名空间里。PackageManager 能扫到 APK、白名单也授予了，
但应用进程 `open()` 自己的 APK 会 **ENOENT**：

```
E LoadedApk: ClassNotFoundException ... on path: DexPathList[[],...]
E torola.fmplayer: Failed to open APK '/system/priv-app/FMPlayer/FMPlayer.apk': I/O error
```

旧版的做法是再 `pm install` 一份到 `/data/app`（“系统应用更新”）提供可读代码——这就是
**直接覆盖/额外安装**。现在改为让元模块把挂载对应用可见，不再需要 /data 副本。

---

## 二、元模块挂载方案

`hybrid_mount` 扫描常规模块的 `system/` 并合并到系统视图，**不改写系统分区**。
本模块只写两项配置：

| 配置 | 值 | 说明 |
| --- | --- | --- |
| `disable_umount` | `true` | 让应用进程能读到挂载，同时避免 KernelSU 卸载出空洞 |
| `rules.moto_fmplayer_systemizer.default_mode` | `overlay` | 不逐文件 bind，避免“挂载间隙”类检测 |

`meta-config.sh` 会自动检测活动的 `hybrid_mount`（`/data/adb/metamodule`，回退到
`/data/adb/modules/hybrid_mount`；若 `/data/adb/metamodule` 指向其他元模块则直接报错，不再猜测）
并调用其官方 CLI 写入配置：

```sh
hybrid-mount save-config --payload <hex({"disable_umount":true,"rules":{"moto_fmplayer_systemizer":{"default_mode":"overlay"}}})>
```

写入时机：

- **安装时**：`customize.sh` 立即写一次；
- **开机兜底**：`post-fs-data.sh` 在 `hybrid_mount` 的 `metamount.sh` 之前检查一次（先装模块、后装元模块也能自动补上）；
- **手动**：模块列表的“动作”按钮执行 `action.sh` 重新写入。

配置写入成功后会留下 `.metamodule_configured` 标记（内容是配置版本号）。
同一配置版本不会重复写入；本模块升级并提升配置版本时会自动重新写入一次。

> `hybrid_mount` 的可见性开关是**全局**的：开启后，该元模块下所有模块的挂载都会对应用可见。
> 如果你更希望保持全局隐藏，可改用 KernelSU 的应用配置文件：仅对 `com.motorola.fmplayer`
> 关闭 “Umount modules”，然后不要开启上面的全局开关。

> `hybrid_mount` 也支持逐路径 VFS 注入（不是真实挂载，天然不受 `kernel_umount` 影响）。
> 若设备内核有可用的 VFS provider，可把规则改成 `"default_mode": "vfs"` 获得更精细的可见性；
> 本模块默认不启用，因为预编译 VFS 内核模块只覆盖部分 GKI 内核。

### 关于“挂载间隙”检测

`magic` 后端是逐文件 bind mount，会在 `mountinfo` 里留下非连续的挂载 ID / peer-group，
春秋检测器等工具的“挂载间隙”项会命中。本模块固定使用 **overlay**
后端，并保持 `disable_umount = true`（既不逐文件 bind，也不让 KernelSU 卸载出空洞）。

> 本模块不再支持 `magic_mount_rs`：它只有 bind mount 后端，无法避免“挂载间隙”。

---

## 三、模块内容（纯内容模块）

| 内容 | 路径 |
| --- | --- |
| 播放器 APK（提供 priv-app 身份） | `/system/priv-app/FMPlayer/FMPlayer.apk` |
| 特权权限白名单 | `/system/etc/permissions/privapp-permissions-com.motorola.fmplayer.xml` |
| 补系统特性 | `/system/etc/permissions/moto-fmradioservice-feature.xml` |
| 预授予运行时权限 | `/system/etc/default-permissions/moto-fmplayer-default-permissions.xml` |

白名单必须和 APK **同分区**，这里都放在 `/system`，因此天然满足。

模块不含任何挂载命令，也不再创建 `/data/app` 副本。

---

## 四、安装

1. 先安装并启用 `hybrid_mount` 元模块，重启一次；
2. 安装本模块：

```bash
./build.sh      # 产物 dist/moto-fmplayer-systemizer-v2.0.2.zip
```

3. 在 KernelSU / APatch 里刷入 zip，重启。

从旧版（v1.x，带 /data/app 更新包）升级时，安装脚本会自动移除那份更新，回退到模块提供的
系统副本；若检测到同包名但不是系统应用的更新，会提示你手动确认。

---

## 五、检查与排查

```bash
adb push tools/diag.sh /data/local/tmp/ && adb shell su -c "sh /data/local/tmp/diag.sh"
```

| 现象 | 处理 |
| --- | --- |
| 一启动就崩（`DexPathList[[]]` / Failed to open APK） | `pm path` 应指向 `/system/priv-app/...`；确认 `hybrid_mount` 已启用且 `disable_umount=true`；点一次模块“动作”按钮后重启 |
| 模块内容完全没出现 | 没有元模块，或元模块没扫描到本模块（目录名须等于 `module.prop` 的 `id`）；`logcat -d \| grep -iE 'MagicMount\|hybrid'` 查看 |
| 提示“FM 服务不可用” | `pm path com.motorola.android.fmradio` 为空，缺服务层 |
| 能搜台但没声音 | 插耳机（当天线）；确认 `CAPTURE_AUDIO_OUTPUT` granted |
| 桌面没图标 | `pm enable com.motorola.fmplayer` |
| 春秋检测器报“挂载间隙” | 确认配置是 `default_mode=overlay` 且 `disable_umount=true`；点一次模块“动作”按钮后重启；仍有则检查是否有其他模块使用 magic 后端 |

---

## 六、目录结构

```
module/
├─ module.prop
├─ customize.sh          # 安装检查、迁移旧 /data 更新包、写元模块配置
├─ meta-config.sh        # 检测 hybrid_mount 并写入挂载配置（可手动执行）
├─ post-fs-data.sh       # 元模块后装时的开机兜底配置
├─ action.sh             # “动作”按钮：重新写配置
└─ system/
   ├─ priv-app/FMPlayer/FMPlayer.apk
   └─ etc/{permissions,default-permissions}/*.xml
build.sh                 # 打包
tools/diag.sh            # 手动诊断
```

> 不要重签 APK：会破坏 `MotoFMServiceSecurity` 对客户端证书的校验。
