# 蓝云优享 26.3.1 版本说明

- 版本：`26.3.1`（构建号 `260301000`）
- 基线：`26.3.0`
- 修正重点：**优享版（ilanzou）会员，不是普通版蓝奏云会员**

## 会员（10T）

- 账号接口的空间字段按官方 KiB 解析：`usedSize`、`totalSize`、`vipSize`、`rewardSize`
- 总空间 = `totalSize + vipSize + rewardSize`
- `vipSize > 0` 判定为已开通优享会员，显示「优享会员」
- 会员：**10T 空间**、单文件 **400MB**
- 免费：10GB 空间 / 100MB 单文件

## 界面

- 首页账号卡显示「优享会员」+ 10T 空间进度
- 「我的」会员卡显示 10T、实际用量、会员权益
- 会员模式开关默认开启，可切回免费额度

## 产物

- `LanCloud-Uyou-v26.3.1-android.apk`
- `LanCloud-Uyou-v26.3.1-ios-unsigned.ipa`
- `LanCloud-Uyou-v26.3.1-source.zip`
