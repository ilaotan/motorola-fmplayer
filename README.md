# Moto FM Radio 系统化模块（KernelSU / Magisk）

把 Moto 官方 FM 收音机 `com.motorola.fmplayer` 装进系统并授予特权权限。
已在 **moto G100 国行（XT2533-4 / portov / Android 15）** 上验证可正常启动。

---

## 一、这套东西为什么难装

对这个 APK（02.05.0059，targetSdk 34）反编译核对过，它要跑起来需要六件事：

1. **必须在 priv-app**：`CAPTURE_AUDIO_OUTPUT`（signature|privileged）只给 priv-app。
2. **必须写特权权限白名单**：`ro.control_privapp_permissions=enforce` 下缺白名单就不授权。
3. **它自己没有 FM 硬件通路**：`FMUtils.isFMServiceAvailable()` 要求
   - 能 resolve `com.motorola.android.fmradio.FMRADIO_SERVICE`
   - `hasSystemFeature("com.motorola.software.fmradioservice")` 为 true
   本机这两项都在（服务在 `/system_ext/app/FMRadioService`），只是**特性声明被裁掉了**，模块补上。
4. **绑定服务要 `com.motorola.android.permission.USEFMRADIO`**：普通安装拿不到，只能靠 priv-app + 白名单。
5. **`uses-library com.motorola.motosignature`（required=true）**：本机 `/system/framework/com.motorola.motosignature.jar` 存在。
6. 硬件前提：FM 芯片 + 有线耳机天线。

### 真正的坑：模块挂载对普通应用不可见

本机开着 KernelSU 的 `kernel_umount`（配合 Magic Mount-rs 元模块），
**所有模块挂载只存在于 system_server / root 的命名空间里**，普通应用进程拿到的是干净命名空间。

结果就是：PackageManager 能把系统里的 APK 扫进来、白名单权限也确实授予了
（`CAPTURE_AUDIO_OUTPUT: granted=true`、`USEFMRADIO: granted=true`），
但应用进程 `open()` 自己的 APK 会 **ENOENT**，一启动就崩：

```
E LoadedApk: ClassNotFoundException: androidx.core.app.CoreComponentFactory on path: DexPathList[[],...]
E torola.fmplayer: Failed to open APK '/system/priv-app/FMPlayer/FMPlayer.apk': I/O error
E AndroidRuntime: FATAL EXCEPTION ... NullPointerException at handleBindApplication
```

这就是“放进 /system 也用不了 / 秒退”的真正原因，跟权限无关。

---

## 二、解决办法：系统副本给身份，/data 副本给代码

Android 允许**系统应用的更新包**保留特权：系统分区里存在同名系统应用时，
装到 `/data/app` 的更新包依然是 `SYSTEM | UPDATED_SYSTEM_APP`，白名单里的特权权限照常授予，
而代码从 `/data/app` 读取——应用进程完全能读。

所以模块做两件事：

1. 开机前由 KernelSU 挂载：`/system/priv-app/FMPlayer/FMPlayer.apk` → 提供 priv-app 身份、触发特权授权；
2. 开机后 `service.sh` 执行 `pm install -r -d` 装同一份 APK 到 `/data/app` → 提供可读的代码。

实测结果：`flags=[SYSTEM HAS_CODE UPDATED_SYSTEM_APP ...]`，
`CAPTURE_AUDIO_OUTPUT` / `USEFMRADIO` 均 granted，界面正常拉起（`Displayed ...FMMainActivityDark +591ms`）。

> 副作用：设置里“卸载更新”后应用会退回系统副本并再次崩溃，重启即可自动修好。

---

## 三、模块内容

| 内容 | 路径 |
| --- | --- |
| 播放器 APK（系统副本，提供特权身份） | `/system/priv-app/FMPlayer/FMPlayer.apk` |
| 特权权限白名单 | 与 APK 同分区的 `etc/permissions/privapp-permissions-com.motorola.fmplayer.xml` |
| 补系统特性 | 同分区 `etc/permissions/moto-fmradioservice-feature.xml` |
| 预授予运行时权限 | 同分区 `etc/default-permissions/moto-fmplayer-default-permissions.xml` |
| 开机安装/自愈 + 自检 | `service.sh` → `/data/local/tmp/moto_fmplayer_diag.txt` |

`customize.sh` 会先找 `/system|/system_ext|/product` 下 `priv-app` 里名字带 `Player` 的**空目录**
（国行 ROM 删应用后常留下空壳），把 APK 和白名单放进同一分区；找不到就装 `/system/priv-app/FMPlayer`。

白名单必须和 APK **同分区**，否则不生效。

---

## 四、安装

```bash
./build.sh      # 产物 dist/moto-fmplayer-systemizer-v1.1.0.zip
```

在 KernelSU / Magisk 里刷入 zip，重启。首次开机后 `service.sh` 会自动把 APK 装到 `/data/app`（约多花十几秒）。

---

## 五、检查与排查

```bash
su -c "cat /data/local/tmp/moto_fmplayer_diag.txt"
adb push tools/diag.sh /data/local/tmp/ && adb shell su -c "sh /data/local/tmp/diag.sh"
```

| 现象 | 处理 |
| --- | --- |
| 一启动就崩（`DexPathList[[]]` / Failed to open APK） | `pm path com.motorola.fmplayer` 还是 `/system/...`，说明更新没装上；手动 `pm install -r -d` 模块里的 `FMPlayer.apk` |
| 提示“FM 服务不可用” | `pm path com.motorola.android.fmradio` 为空，缺服务层 |
| 能搜台但没声音 | 插耳机（当天线）；确认 `CAPTURE_AUDIO_OUTPUT` granted |
| 桌面没图标 | `pm enable com.motorola.fmplayer` |

---

## 六、目录结构

```
module/
├─ module.prop
├─ customize.sh          # 探测空目录/分区、依赖检查、权限兜底
├─ service.sh            # 开机装更新包、补运行时权限、自检
└─ system/
   ├─ priv-app/FMPlayer/FMPlayer.apk
   └─ etc/{permissions,default-permissions}/*.xml
build.sh                 # 打包
tools/diag.sh            # 手动诊断
```

> 不要重签 APK：会破坏 `MotoFMServiceSecurity` 对客户端证书的校验。
