# Agent Hub（iOS）

能装进 iPhone 的原生 SwiftUI App。工作区数据存在手机沙盒里（Application Support），不需要电脑一直开着后台服务。权限模型与 Python 原型一致：每个智能体只能写自己的目录；`shared/` 对智能体只读；写入共享区必须先提案、再由你批准。

本工程只用 Apple 系统框架（SwiftUI、Foundation），没有第三方包，也不会调用任何付费 API 或外部智能体接口（当前是本地 Stub）。

Python 原型仍在独立目录 `/workspace/agent-hub/`，本项目没有改动它。

## 项目结构

```
agent-hub-ios/
  README.md
  AgentHub.xcodeproj/
    project.pbxproj
    xcshareddata/xcschemes/AgentHub.xcscheme
  AgentHub/
    Info.plist
    Assets.xcassets/          # App 图标与强调色
    App/
      AgentHubApp.swift       # 应用入口
      RootTabView.swift       # 底部三个标签
      HubStore.swift          # 界面状态
    Core/                     # 可单测的工作区 / 权限 / 提案逻辑（不依赖 SwiftUI）
      ScopedWorkspaceView.swift
      ProposalStore.swift
      Hub.swift
      Connectors.swift
      ...
    Views/
      SharedTabView.swift     # 共享区
      AgentsTabView.swift     # 智能体
      ApprovalsTabView.swift  # 审批
      ...
  AgentHubTests/
    AgentHubTests.swift       # 权限隔离与审批流单元测试
```

## 在 Xcode 里打开并装到 iPhone

1. 把整个 `agent-hub-ios` 文件夹拷到你的 Mac（需安装 Xcode 15 或更高版本，并已登录 Apple ID）。
2. 双击打开 `AgentHub.xcodeproj`（不要自己再往工程里加文件，源码已经全部编入工程）。
3. 用数据线连接 iPhone，解锁手机；若弹出「要信任这台电脑吗」，点信任。
4. 在 Xcode 顶部的运行目标里选中你的 iPhone（不要选 Simulator，若你要装到真机）。
5. 选择工程里的 **AgentHub** target → **Signing & Capabilities**：
   - 勾选 **Automatically manage signing**
   - **Team** 选你的 Apple ID 对应的 **Personal Team**（Xcode → Settings → Accounts 里添加 Apple ID 即可，不必付费）
   - 若 Bundle ID `com.okbuok.AgentHub` 被占用或报错，改成一个独一无二的，例如 `com.你的名字.AgentHub`
6. 点左上角运行按钮（或 `Cmd+R`）。第一次可能会提示准备开发者资源，等一两分钟。
7. 若 iPhone 提示「未受信任的开发者」：打开 **设置 → 通用 → VPN 与设备管理**（或「设备管理」），点你的 Apple ID，选 **信任**。然后再回 Xcode 运行一次。
8. 免费个人团队的签名大约 7 天过期，过期后在 Xcode 里再 Run 一次即可续期。

说明：把 App 上架 App Store 需要付费的 Apple Developer 账号（每年缴费），这超出本次范围，工程里也没有配置商店发布。

在 Mac 上跑单元测试：打开工程后菜单 **Product → Test**（`Cmd+U`）。本 Linux 环境没有 Swift / Xcode，无法在这里编译或跑 iOS 模拟器。

## 第一次打开怎么用

首次启动会自动在沙盒里生成演示数据：已注册 `grok` / `claude` / `muse`，有一条示例线程、一条已批准写入 `shared/summary.md` 的记录，以及两条待审批提案。

底部三个标签：

- **共享区**：看统一线程（用户消息、智能体回复、决策、批准/拒绝记录），浏览共享文件，发消息，记录最终决策。
- **智能体**：切换智能体，查看各自的 `memory.md`、`notes/`、`replies/`，也可以添加新智能体。
- **审批**：角标是待审数量；可预览提案（提出者、目标路径、摘要、内容），一点「批准写入」才会由控制器写入 `shared/` 并记入线程；点「拒绝」则不改任何共享文件。

发消息后，本地 Stub 会写入该智能体自己的目录，并提交一条追加到 `shared/summary.md` 的提案，等你审批。智能体无法直接改 `shared/`，也无法通过 `../` 穿越写入他人目录或受保护文件（`thread.jsonl`、`decisions.md`）。
