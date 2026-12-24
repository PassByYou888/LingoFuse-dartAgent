# LingoFuse-dartAgent — Dart Client for Z-AgentHub

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [github.com/PassByYou888/Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/LingoFuse-dartAgent/issues)

English | [简体中文](README_zh.md)

**Official Dart client for [Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub).** It connects to the unified LingoFuse JSON protocol and does not contain a self-hosted Python LLM or agent service.

All agent capabilities — local or remote models, multimodal input, structured output, sessions, task orchestration, MCP and authentication — are provided by Z-AgentHub. This package supplies the Dart client, the bundled LingoFuse Dart binding and an interoperability probe.

---

<!-- z-agenthub-language-fit-start -->

## Dart: one codebase, an Agent behind every tap

A Flutter product team ships the same feature to Android, iOS, desktop and web, then discovers that every platform has a slightly different way to fail. An Agent that lives behind a typed Dart client can turn one intent into a consistent device-aware flow.

### Flutter moment: pain and Agent-assisted path

| App moment | Flutter pain | Dart client + Hub |
| --- | --- | --- |
| Multi-step form | State lost on rotation | Session holds form steps |
| Device lookup | Platform channel per OS | One typed tool interface |
| Error recovery | Generic dialog and retry | Agent proposes next action |

### Tap to platform action, with one control point

```mermaid
flowchart LR
    Tap["Tap or form submit"] --> UI["Flutter widget"]
    UI --> Client["Dart ZAgentHub client"]
    Client --> Hub["Z-AgentHub plan"]
    Hub --> Tool["Device or app tool"]
    Tool --> Platform["Android / iOS / desktop / web"]
    Platform --> State["Validated UI state"]
    State --> UI
```

### Where cross-platform UI work breaks down

- Widget state, async gaps and platform channels interact badly; a flow that works on one platform can overflow or stall on another.
- Dart's backend ecosystem is small, so teams either hand-roll services or add a second language just to reach an Agent.
- Generated widgets often look plausible but ignore lifecycle, accessibility or platform differences, creating rework at review time.

### What this client makes practical for Flutter teams

- Use a typed Dart client and bundled binding from app, desktop or a small Dart service; Z-AgentHub owns models, sessions and tool planning.
- Expose device-safe actions such as form filling, local file reads and notification preparation as tools, then let the Hub request them one step at a time.
- Keep the same session visible to a web console or a backend worker, so a user can start on a phone and finish on a larger screen.

The Hub reasons, plans and stores sessions; this repository supplies the Dart client, binding and probe. Flutter keeps control of rendering, lifecycle and platform UX.

---

## Architecture

```mermaid
flowchart LR
    subgraph CLIENT["Dart side (this repository)"]
        APP["Dart application"]
        SDK["Client<br/>lib/z_agenthub_client.dart"]
        PROBE["Probe<br/>bin/z_agenthub_probe.dart"]
        BIND["Vendored binding<br/>lib/src/**"]
    end
    subgraph LF["LingoFuse"]
        EP["ipc:z_agenthub"]
        NAME["ZAgentHub"]
        DLL["LingoFuse64.dll"]
    end
    subgraph HUB["Z-AgentHub server"]
        RT["HubRuntime"]
        CAP["Models / multimodal / sessions / orchestration / MCP"]
    end
    APP --> SDK --> BIND --> EP --> NAME --> RT
    PROBE --> SDK
    BIND --> DLL
    RT --> CAP
```

| Layer | Responsibility |
| --- | --- |
| Z-AgentHub | Agent loop, models, sessions, MCP, auth |
| LingoFuse | IPC transport, JSON Call and error envelope |
| This package | Dart client, bundled binding and probe |

---

## Unified protocol

- Default endpoint: `ipc:z_agenthub`
- Target application: `ZAgentHub`
- Transport: LingoFuse JSON Call
- Success envelope: `{"ok":true,"status":200,"data":{...}}`
- Error envelope: `{"ok":false,"status":<code>,"error":"...","data":{...}}`
- Authentication: add a `token` field when the server enables auth
- Capabilities: 22 JSON APIs for discovery, sessions, tasks and orchestration

`service_info` returns service information directly; every other business API uses the envelope. The client calls `service_info`, `health` and `manifest` first, then creates a session or submits tasks.

### Client API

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
      'Summarize the current task',
      ChatOptions(sessionId: session.id),
    );
    print('${info['version']} ${reply.answer}');
    client.deleteSession(session.id);
  } finally {
    client.close();
  }
}
```

Methods:

- `Client.connect(options)` / `close()`: manage the LingoFuse IPC connection
- `callRaw(api, payload)`: generic raw call returning the full JSON object
- `serviceInfo()`, `health()`, `manifest()`, `tools()`: discovery
- `createSession(title, agent: ...)`: create a session
- `listSessions(limit: ...)`, `getSession(id)`, `deleteSession(id)`: sessions
- `chat(message, options)`: send a message, return task id, task and answer
- `Transport`: injectable transport used by the protocol self-test

Any of the 22 APIs can be called through `callRaw`.

---

## Quick start

### 1. Start the Z-AgentHub LingoFuse server

Follow the [Z-AgentHub client integration guide](https://github.com/PassByYou888/Z-AgentHub/blob/main/docs/CLIENT_INTEGRATION.md) and start the server on `ipc:z_agenthub`.

### 2. Requirements

- Dart 3.6 or later
- `ffi` and `path` packages from pub (resolved by `dart pub get`)
- `LingoFuse64.dll` / `liblingofuse.so` / `liblingofuse.dylib` and its companion libraries on the loader search path

### 3. Fetch dependencies and run the protocol self-test

```powershell
dart pub get
dart run test/protocol_self_test.dart
```

Expected result: `passed=9 failed=0`.

### 4. Run the interoperability probe

```powershell
dart run bin/z_agenthub_probe.dart
```

Or pass arguments:

```powershell
dart run bin/z_agenthub_probe.dart --endpoint ipc:z_agenthub --app ZAgentHub --timeout 10000 --chat "Hello"
```

Use `--session <id>` to join an existing session, `--keep-session` to keep a created session, and `--delete-session` to delete the target session before exit. Environment variables: `Z_AGENTHUB_ENDPOINT`, `Z_AGENTHUB_APP`, `Z_AGENTHUB_TOKEN`, `Z_AGENTHUB_SESSION`.

Successful output is one JSON object. The native library may print a `Quiet = True` status line before it. The object contains `service`, `version`, `apis_count`, `health_ok`, `tools_count`, `session_ok`, `list_contains_session`, `roundtrip` and `session_deleted`.

---

## Repository layout

| Path | Description |
| --- | --- |
| `lib/z_agenthub.dart` | Public library entry point |
| `lib/z_agenthub_client.dart` | Z-AgentHub Dart client and LingoFuse transport |
| `lib/lingofuse.dart`, `lib/src/**` | Vendored LingoFuse Dart binding |
| `bin/z_agenthub_probe.dart` | Unified-protocol probe |
| `test/protocol_self_test.dart` | Protocol and client self-test |
| `pubspec.yaml` | Package manifest (`ffi`, `path`) |

---

## Cross-language interoperability

All official clients share the same endpoint, target application name and JSON contract:

- [LingoFuse-pasAgent](https://github.com/PassByYou888/LingoFuse-pasAgent) (Pascal v1)
- [LingoFuse-pasAgent-v3](https://github.com/PassByYou888/LingoFuse-pasAgent-v3) (Pascal v3)
- [LingoFuse-cppAgent](https://github.com/PassByYou888/LingoFuse-cppAgent) (C++)
- [LingoFuse-csharpAgent](https://github.com/PassByYou888/LingoFuse-csharpAgent) (C#)
- [LingoFuse-tsAgent](https://github.com/PassByYou888/LingoFuse-tsAgent) (TypeScript)
- [LingoFuse-goAgent](https://github.com/PassByYou888/LingoFuse-goAgent) (Go)
- [LingoFuse-rustAgent](https://github.com/PassByYou888/LingoFuse-rustAgent) (Rust)
- [LingoFuse-javaAgent](https://github.com/PassByYou888/LingoFuse-javaAgent) (Java)
- [LingoFuse-pythonAgent](https://github.com/PassByYou888/LingoFuse-pythonAgent) (Python)
- [LingoFuse-rubyAgent](https://github.com/PassByYou888/LingoFuse-rubyAgent) (Ruby)
- [LingoFuse-dartAgent](https://github.com/PassByYou888/LingoFuse-dartAgent) (Dart, this repository)

Sessions and tasks created by one language client are stored in the same Z-AgentHub instance and can be inspected or continued by any other client.

---

## Boundaries

- This package does not contain model inference, the agent loop, provider gateway, session storage, task orchestration or an MCP server. Those belong to Z-AgentHub.
- Server capabilities are defined by the live `manifest` response.
- `lib/src/**` is the low-level LingoFuse Dart binding; `lib/z_agenthub_client.dart` adds the Z-AgentHub protocol client on top of it.

## License

MIT. See [LICENSE](LICENSE).

## 授权与法律风险自评清单

> 本清单为工程自评，不构成法律意见，也不构成权利无瑕疵担保；使用或分发前请阅读根 `LICENSE`、`THIRD_PARTY_NOTICES.md` 与 `LICENSES/`。

- **根许可**：MIT（见根目录 `LICENSE`）；第三方组件（如有）保留其原许可。
- **源码再分发**：保留根 `LICENSE`、版权声明、源文件头归属与第三方许可提示；修改第三方文件须保留原声明并注明修改。
- **二进制与模型分发**：随包附带本仓库的许可与第三方声明；若 Release 附件包含第三方库/模型，按上游要求附带其许可全文与归属。
- **商业/闭源分发**：可保留版权与许可声明后使用原创部分；如包含 GPL/LGPL/专有第三方文件，须先逐项核对其义务并替换或取得授权。
- **专利与标准**：如涉及编解码、算法、模型或行业标准，仓库许可不授予专利许可，商业分发前自行做 FTO/专利评估。
- **无担保**：软件按“现状”提供，不附带适销性、特定用途适用性或不侵权担保，使用风险自担。
- **结论**：如不能接受上述任一残余风险，请先替换相关组件、取得授权或停止使用/分发。
