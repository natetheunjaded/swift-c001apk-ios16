# S001 iOS 16 兼容改造说明

本分支 `ios16-compat` 将 Swift C001APK (S001) 的最低系统版本从 **iOS 26.1** 降到 **iOS 16.0**。

## 编译策略

关键认知：**编译工具链版本 ≠ 运行时最低版本**。

- 仍需用 **Xcode 26**（Swift 6.2 / iOS 26 SDK）编译，因为源码保留了 Swift 6 严格并发、`nonisolated(unsafe)`、`@preconcurrency` 等语言特性。
- 只把 **deployment target** 降为 16.0（`project.yml`、`Package.swift`）。
- 所有 iOS 17+/18+/26 专有 API 通过 `if #available` 在运行时分流：新系统走原生效果，iOS 16 走降级实现。

## 编译步骤

```bash
brew install xcodegen                 # 若未安装
xcodegen generate                     # 生成 C001APK.xcodeproj
open C001APK.xcodeproj
```

在 Xcode 中选择 iOS 16+ 的模拟器或真机，Scheme 选 `C001APK`，Command+B 编译。

> 也可命令行编译（需先把 DEVELOPMENT_TEAM 设为你的团队或用 Signing 关闭）：
> ```bash
> xcodebuild -scheme C001APK -configuration Debug \
>   -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
> ```

## 主要改动（55 个文件）

### 1. 状态层：Observation → ObservableObject（最大块）

`@Observable`（iOS 17+ 的 Observation 框架）在 iOS 16 runtime 不存在，无法用垫片兼容，必须真改：

- 21 个 `@Observable` 类 → `ObservableObject`
- 存储属性加 `@Published`，计算属性/内部状态/常量不加
- `import Observation` → `import Combine`
- `@Environment(AppState.self)`（82 处）→ `@EnvironmentObject`
- `@Bindable`（7 处）→ `@ObservedObject`
- `.environment(appState)` → `.environmentObject(appState)`
- 12 处 `@State` 持有 ObservableObject → `@StateObject`（否则视图不刷新）

### 2. UI API 降级（通过 `C001APK/Compat/iOS16Compat.swift`）

| API | 系统要求 | iOS 16 降级 |
|---|---|---|
| `.glassEffect` / `GlassEffectContainer` (64+14) | iOS 26 | `.ultraThinMaterial` + 描边 |
| `ContentUnavailableView` (47) | iOS 17 | VStack + Label |
| `.scrollEdgeEffectStyle/.Hidden` (32) | iOS 17/18 | 移除 |
| `.onChange(of:){old,new}` (113) | iOS 17 | 单参数闭包（2 处用 State 保留边沿检测） |
| `.snappy` (143) | iOS 17 | `.spring` |
| `.symbolEffect` (3) | iOS 17 | `.opacity` |
| `Tab()` / `.sidebarAdaptable` / `.tabBarMinimizeBehavior` | iOS 18 | 传统 `.tabItem` + `.tag` |
| `containerRelativeFrame` / `scrollTargetBehavior` / `scrollTargetLayout` (42) | iOS 17 | compat 垫片（分页对齐降级） |
| `onScrollGeometryChange` (15) | iOS 17 | 移除（滚动联动降级） |

### 3. 配置

- `project.yml`: deploymentTarget 与 IPHONEOS_DEPLOYMENT_TARGET → 16.0
- `Packages/CoolapkKit/Package.swift`: `.iOS("16.0")`

## iOS 16 上的功能降级（视觉/交互，不影响主流程）

- 液态玻璃 → 毛玻璃 + 描边（无折射动画）
- 顶部/边缘滚动效果弱化；分类栏不随滚动自动联动
- 分页吸附动画在 iOS 16 上改为近似实现
- 转场动画由 `.snappy` 改为等价 `.spring`（观感略有差异）

所有网络、登录、内容过滤、收藏、消息、发布等核心功能保持完整。

## 校验状态

- 全仓库 Swift 源码通过 `swiftc -parse` 语法解析（0 个真实语法错误）。
- **本机无 Xcode / iOS SDK，未做完整编译与真机运行验证**。请在 Xcode 26 上按上述步骤编译验证；若个别 SwiftUI 类型推断报错，多为 compat 垫片处，按报错调整即可。
