# XMP Filter Builder

一个跨平台 Flutter APP，用来处理两类输入：

- 图片文件：如果图片内嵌了 `XMP-crs`，直接提取出 `.xmp`
- JSON 文件：如果是类似 `FeHelper` 导出的 EXIF / XMP JSON，且其中包含 `XMP-crs`，则重建 `.xmp`

如果输入里没有 `XMP-crs`，APP 会明确输出原因，不会生成假文件。

## 目标平台

- Android
- iOS
- Windows
- macOS

## 当前仓库内容

当前仓库已经包含：

- Flutter 应用源码
- `XMP-crs` 检测逻辑
- 图片内嵌 XMP 提取逻辑
- JSON 到 XMP 的重建逻辑
- 导出和分享 `.xmp` 文件的流程

当前机器没有安装 Flutter，因此我没有在本机生成 `android/`、`ios/`、`windows/`、`macos/` 平台壳目录，也没有跑编译。

## 启动方式

先安装 Flutter，然后在项目根目录执行：

```bash
flutter create .
flutter pub get
flutter run
```

如果你只想补齐指定平台，也可以先启用对应桌面/移动端支持。

## 使用逻辑

1. 选择一个或多个图片 / JSON 文件
2. APP 会自动判断每个输入的类型
3. 检测是否存在 `XMP-crs`
4. 如果存在，生成标准 `.xmp` 内容
5. 将成功结果写入临时目录，并调用系统分享/批量导出
6. 如果不存在，逐项展示原因

## 输入规则

### 图片

支持检查图片二进制中是否存在内嵌 XMP 包。

成功条件：

- 找到 XMP 包
- 解析后存在 `crs:` 命名空间内容

失败原因示例：

- 图片中没有内嵌 XMP
- 图片中有 XMP，但没有 `XMP-crs`
- 图片文件无法读取

### JSON

当前重点支持你这次使用的 `FeHelper` 风格 JSON：

```json
{
  "exif": {
    "XMP-crs": [
      { "tagname": "Exposure2012", "content": "0.00" }
    ]
  }
}
```

成功条件：

- JSON 可解析
- 根节点存在 `exif`
- `exif` 下存在 `XMP-crs`
- `XMP-crs` 非空

失败原因示例：

- JSON 结构不符合预期
- 不存在 `XMP-crs`
- `XMP-crs` 为空

## 说明

对于图片输入，如果图中内嵌的是完整 XMP 包，APP 会优先直接提取原始 XMP 内容。

对于 JSON 输入，APP 会根据 JSON 中的 XMP 分组重建标准 XMP。常见的全局参数、曲线和列表型参数都支持；重复标签会按 `rdf:Seq` 方式写出。

## 批量版能力

- 一次选择多个文件
- 每个文件单独判断成功或失败
- 顶部显示总数、成功数、失败数
- 成功结果支持一次性批量导出 / 分享
