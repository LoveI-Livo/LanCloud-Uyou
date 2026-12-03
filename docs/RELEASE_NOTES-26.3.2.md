# 蓝云优享 26.3.2 版本说明

- 版本：`26.3.2`（构建号 `260302000`）
- 基线：`26.3.1`

## 补充会员能力

- 回收站：列表、恢复、彻底删除、清空
  - 列表 `/proved/record/recycle/list`
  - 恢复 `/proved/file/resume`
  - 彻底删除 `/proved/file/delete` status=-1
- 在线预览：图片、视频、PDF、文本

## 会员空间

- 按优享版官方字段解析：`usedSize / totalSize / vipSize / rewardSize`（KiB）
- `vipSize > 0` 判定为优享会员，显示 10T 空间
