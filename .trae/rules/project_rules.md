# 项目协作规范（Trae 会话必读）

完整说明见仓库根目录 `AGENTS.md`，本文件是同一套规则的会话内副本。

## 分支与清理

- 默认分支是 `main`；没有 `master`，不要创建 `master`。
- 最终代码必须合并进 `main` 并推送，不能只留在 `trae/agent-*` 临时分支。
- 合并后删除本地和远端的 `trae/agent-*` 分支。
- 空闲时远端只应存在 `main`；禁止 force-push `main`。

## 合并与发布

```sh
git checkout main
git merge --ff-only <branch>
git push origin main
git ls-remote --heads origin   # 确认只剩 main
```

- 版本号改 `module/module.prop` 的 `version` / `versionCode`。
- `./build.sh` 生成 `dist/moto-fmplayer-systemizer-vX.Y.Z.zip`。
- tag 打在 `main` HEAD，`gh release create` 上传 zip，notes 写变更和 SHA256。
- 不要提交 `dist/` 和 zip。

## 模块行为

- 模块只提供 `/system/priv-app` 基座 + 3 个权限 XML，不卸载用户的 `/data/app` 版 FM。
- `/data/app` 更新包会继承 priv-app 权限；只有 FM 直接跑 `/system/priv-app` 且启动崩溃时，
  才提示对 FM 单独关闭 Umount modules。
- Hybrid 全局 `disable_umount` 保持 `false`，不要全局暴露挂载。
- 不要重签 APK。
