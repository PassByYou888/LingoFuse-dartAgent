# LingoFuse-dartAgent — Z-AgentHub 官方 Dart 客户端

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [github.com/PassByYou888/Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/LingoFuse-dartAgent/issues)

> 中文版：[readme_zh.md](readme_zh.md) | English version: [readme.md](readme.md)

**Z-AgentHub 的官方 Dart 客户端。** 它通过统一的 LingoFuse JSON 协议接入应用中枢，不包含自建的 Python LLM 或智能体服务。

本地或远端模型、多模态输入、结构化输出、会话、任务编排、MCP 与鉴权均由 Z-AgentHub 提供。本仓库只提供 Dart 客户端、内置的 LingoFuse Dart 绑定和联调探针。

---

<!-- z-agenthub-language-fit-start -->

## Dart：一套代码，让每一次点击背后都有 Agent

Flutter 团队把同一个功能发到 Android、iOS、桌面和 Web，然后发现每个平台的失败方式都略有不同。放在类型化 Dart 客户端后面的 Agent，可以把一个意图变成一致、感知设备的流程。

### Flutter 场景：烦恼与 Agent 通路

| 应用场景 | Flutter 烦恼 | Dart 客户端加 Hub |
| --- | --- | --- |
| 多步表单 | 旋转后状态丢失 | 会话保存表单步骤 |
| 设备查询 | 每个系统一套通道 | 统一类型化工具接口 |
| 错误恢复 | 通用弹窗加重试 | Agent 提出下一步动作 |

### 一次点击到平台动作，一个控制点

```mermaid
flowchart LR
    Tap["点击或提交表单"] --> UI["Flutter Widget"]
    UI --> Client["Dart ZAgentHub 客户端"]
    Client --> Hub["Z-AgentHub 规划"]
    Hub --> Tool["设备或应用工具"]
    Tool --> Platform["Android / iOS / 桌面 / Web"]
    Platform --> State["校验后的 UI 状态"]
    State --> UI
```

### 跨端 UI 工作为什么容易崩

- Widget 状态、异步间隙和平台通道互相影响；一个平台正常的流程，换端就可能溢出或卡住。
- Dart 后端生态较小，团队要么手写服务，要么为了接 Agent 再引入一门语言。
- 生成的 Widget 看起来像样，却常忽略生命周期、可访问性或平台差异，评审时又要返工。

### Dart 客户端给 Flutter 团队的实际价值

- 在应用、桌面端或小型 Dart 服务里使用类型化客户端和内置绑定；模型、会话和工具规划归 Z-AgentHub。
- 把表单填写、本地文件读取、通知准备等设备安全动作暴露成工具，由 Hub 一步一步请求执行。
- Web 控制台或后端 Worker 能看到同一会话，用户能在手机上开始、在大屏上继续。

Hub 负责推理、规划和会话存储；本仓库提供 Dart 客户端、绑定和探针。渲染、生命周期和平台体验仍归 Flutter。

---

## 架构

```mermaid
flowchart LR
    subgraph CLIENT["Dart 侧（本仓库）"]
        APP["Dart 应用"]
        SDK["Client<br/>lib/z_agenthub_client.dart"]
        PROBE["联调探针<br/>bin/z_agenthub_probe.dart"]
        BIND["内置绑定<br/>lib/src/**"]
    end
    subgraph LF["LingoFuse"]
        EP["ipc:z_agenthub"]
        NAME["ZAgentHub"]
        DLL["LingoFuse64.dll"]
    end
    subgraph HUB["Z-AgentHub 服务端"]
        RT["HubRuntime"]
        CAP["模型 / 多模态 / 会话 / 编排 / MCP"]
    end
    APP --> SDK --> BIND --> EP --> NAME --> RT
    PROBE --> SDK
    BIND --> DLL
    RT --> CAP
```

| 层 | 职责 |
| --- | --- |
| Z-AgentHub | 智能体循环、模型、会话、任务、MCP、鉴权 |
| LingoFuse | IPC 传输、JSON Call 与错误信封 |
| 本包 | 基于内置绑定的 Dart 客户端与联调探针 |

---

## 统一协议

- 默认端点：`ipc:z_agenthub`
- 目标应用名：`ZAgentHub`
- 传输方式：LingoFuse JSON Call
- 成功信封：`{"ok":true,"status":200,"data":{...}}`
- 错误信封：`{"ok":false,"status":<code>,"error":"...","data":{...}}`
- 鉴权：服务端开启鉴权时，在请求中加入 `token` 字段
- 能力范围：22 个 JSON API，覆盖发现、会话、任务与编排

`service_info` 直接返回服务信息，其余业务 API 均使用信封格式。客户端先调用 `service_info`、`health`、`manifest`，再创建会话或提交任务。

### 客户端 API

```dart
import 'package:lingofuse_dart_agent/z_agenthub.dart';

void main() {
  final client = Client.connect(const ClientOptions(
    endpoint: 'ipc:z_agenthub',
    appName: 'ZAgentHub',
    timeoutMs: 10000,
  ));
  try {
    final info = client.serviceInfo();
    final session = client.createSession('dart-demo');
    final reply = client.chat(
      '总结当前任务',
      ChatOptions(sessionId: session.id),
    );
    print('${info['version']} ${reply.answer}');
    client.deleteSession(session.id);
  } finally {
    client.close();
  }
}
```

主要方法：

- `Client.connect(options)` / `close()`：建立和关闭 LingoFuse IPC 连接
- `callRaw(api, payload)`：通用原始调用，返回完整 JSON 对象
- `serviceInfo()`、`health()`、`manifest()`、`tools()`：服务发现
- `createSession(title, agent: ...)`：创建会话
- `listSessions(limit: ...)`、`getSession(id)`、`deleteSession(id)`：会话管理
- `chat(message, options)`：发送消息，返回任务 ID、任务与回答
- `Transport`：可注入传输层，供协议自测使用

全部 22 个 API 都可以通过 `callRaw` 调用。

---

## 快速开始

### 1. 启动 Z-AgentHub 的 LingoFuse 服务端

按照 [Z-AgentHub 客户端接入指南](https://github.com/PassByYou888/Z-AgentHub/blob/main/docs/CLIENT_INTEGRATION_zh.md) 启动服务端，监听 `ipc:z_agenthub`。

### 2. 环境要求

- Dart 3.6 或更高版本
- pub 依赖 `ffi` 与 `path`（由 `dart pub get` 解析）
- `LingoFuse64.dll` / `liblingofuse.so` / `liblingofuse.dylib` 及其配套动态库位于动态库搜索路径

### 3. 拉取依赖并运行协议自测

```powershell
dart pub get
dart run test/protocol_self_test.dart
```

预期结果：`passed=9 failed=0`。

### 4. 运行联调探针

```powershell
dart run bin/z_agenthub_probe.dart
```

也可以传参：

```powershell
dart run bin/z_agenthub_probe.dart --endpoint ipc:z_agenthub --app ZAgentHub --timeout 10000 --chat "你好"
```

`--session <id>` 用于加入已有会话，`--keep-session` 保留新建会话，`--delete-session` 在退出前删除目标会话。支持环境变量：`Z_AGENTHUB_ENDPOINT`、`Z_AGENTHUB_APP`、`Z_AGENTHUB_TOKEN`、`Z_AGENTHUB_SESSION`。

成功时输出一个 JSON 对象（原生库可能先打印一行 `Quiet = True`）。其中包含 `service`、`version`、`apis_count`、`health_ok`、`tools_count`、`session_ok`、`list_contains_session`、`roundtrip`、`session_deleted`。

---

## 仓库结构

| 路径 | 说明 |
| --- | --- |
| `lib/z_agenthub.dart` | 公共库入口 |
| `lib/z_agenthub_client.dart` | Z-AgentHub Dart 客户端与 LingoFuse 传输层 |
| `lib/lingofuse.dart`、`lib/src/**` | 内置的 LingoFuse Dart 绑定 |
| `bin/z_agenthub_probe.dart` | 统一协议联调探针 |
| `test/protocol_self_test.dart` | 协议与客户端自测 |
| `pubspec.yaml` | 包清单（`ffi`、`path`） |

---

## 跨语言互通

所有官方客户端共用同一个端点、目标应用名与 JSON 契约：

- [LingoFuse-pasAgent](https://github.com/PassByYou888/LingoFuse-pasAgent)（Pascal v1）
- [LingoFuse-pasAgent-v3](https://github.com/PassByYou888/LingoFuse-pasAgent-v3)（Pascal v3）
- [LingoFuse-cppAgent](https://github.com/PassByYou888/LingoFuse-cppAgent)（C++）
- [LingoFuse-csharpAgent](https://github.com/PassByYou888/LingoFuse-csharpAgent)（C#）
- [LingoFuse-tsAgent](https://github.com/PassByYou888/LingoFuse-tsAgent)（TypeScript）
- [LingoFuse-goAgent](https://github.com/PassByYou888/LingoFuse-goAgent)（Go）
- [LingoFuse-rustAgent](https://github.com/PassByYou888/LingoFuse-rustAgent)（Rust）
- [LingoFuse-javaAgent](https://github.com/PassByYou888/LingoFuse-javaAgent)（Java）
- [LingoFuse-pythonAgent](https://github.com/PassByYou888/LingoFuse-pythonAgent)（Python）
- [LingoFuse-rubyAgent](https://github.com/PassByYou888/LingoFuse-rubyAgent)（Ruby）
- [LingoFuse-dartAgent](https://github.com/PassByYou888/LingoFuse-dartAgent)（Dart，本仓库）

任一语言客户端创建的会话与任务都保存在同一个 Z-AgentHub 实例中，其他语言的客户端可以直接读取、继续或删除。

---

## 边界说明

- 本包不包含模型推理、智能体循环、Provider 网关、会话存储、任务编排或 MCP 服务端，这些能力都属于 Z-AgentHub。
- 服务端能力以实时 `manifest` 返回为准。
- `lib/src/**` 是底层 LingoFuse Dart 绑定，`lib/z_agenthub_client.dart` 在其之上实现 Z-AgentHub 协议客户端。

## 许可证

MIT，详见 [LICENSE](LICENSE)。
