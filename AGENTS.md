# 项目协作规范

本文件是给后续开发者 / AI 会话的项目级约束，必须遵守。

## 分支

- 默认分支是 `main`。仓库**没有 `master`**，不要创建 `master`。
- 最终代码必须合并进 `main` 并推送；禁止把最终代码只留在 `trae/agent-*` 临时分支。
- `trae/agent-*` 是临时工作分支：合并到 `main` 后，必须同时删除本地和远端临时分支。
- 空闲时远端只应存在 `main`。不要保留内容相同的多余分支。
- 禁止 force-push `main`。

## 提交与合并

- 一个功能/版本尽量 squash 成一个提交，提交信息用中文：
  `feat: ...` / `fix: ...` / `docs: ...`。
- 合并使用 fast-forward：

  ```sh
  git checkout main
  git merge --ff-only <branch>
  git push origin main
  ```

- 推送后必须核对：

  ```sh
  git ls-remote --heads origin
  ```

  确认 `main` 指向发布提交，且没有遗留 `trae/agent-*` 分支。

## 发布

- 版本号在 `module/module.prop`：`version=vX.Y.Z`，`versionCode` 递增。
- 用 `./build.sh` 生成 `dist/moto-fmplayer-systemizer-vX.Y.Z.zip`。
- tag 打在 `main` 的发布提交上：

  ```sh
  git tag X.Y.Z
  git push origin X.Y.Z
  ```

- 用 `gh release create` 发布，附件为 zip，notes 写明变更和 SHA256；
  确认 `draft=false`、`prerelease=false`，且 tag 与 `main` HEAD 一致。
- `dist/` 和 `*.zip` 已在 `.gitignore`，不要提交构建产物。

## 模块行为约束（Moto FM）

- 模块提供 `/system/priv-app` 基座 + 3 个权限 XML，不往 `/data/app` 安装副本。
- **不要卸载**用户已安装的 `/data/app` 版 FM：它是系统应用的更新包，会继承 priv-app 权限。
- `pm path` 指向 `/data/app` 时，不需要关闭 Umount modules；只有 FM 直接运行在
  `/system/priv-app` 且启动报 `Failed to open APK` 时，才提示用户对 FM 单独放行。
- Hybrid 的全局 `disable_umount` 必须保持 `false`，不要为单个模块暴露所有挂载。
- 目标是 `hybrid_mount`：安装脚本必须检查活动元模块，不支持的场景明确报错。
- **不要重签 APK**：会破坏 `MotoFMServiceSecurity` 的证书校验。

## 收尾检查清单

- [ ] `git status` 干净。
- [ ] `main` 与 `origin/main` 指向同一个发布提交。
- [ ] 远端只有 `main`，没有 `trae/agent-*` 临时分支。
- [ ] Release/tag 指向 `main` HEAD。
- [ ] zip 可下载，SHA256 与 release notes 一致。
