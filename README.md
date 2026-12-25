# LingoFuse-dartAgent — Dart Client for Z-AgentHub

> **Z-series open-source navigation**: this project is part of the Z-series open-source ecosystem. Project entry [github.com/PassByYou888/Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · Capability and download overview [zpascal.net](https://zpascal.net/) · Desktop workbench [Z-Studio](https://zpascal.net/zstudio.html) · GitHub [@PassByYou888](https://github.com/PassByYou888) · Feedback [Issues](https://github.com/PassByYou888/LingoFuse-dartAgent/issues)

> Chinese version: [readme_zh.md](readme_zh.md) | English version: [readme.md](readme.md)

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

## Licensing and legal risk self-assessment checklist

> This checklist is an engineering self-assessment. It is not legal advice and does not warrant clean title; read the root `LICENSE`, `THIRD_PARTY_NOTICES.md` and `LICENSES/` before use or distribution.

- **Root license**: MIT (see the root `LICENSE`); third-party components (if any) retain their own licenses.
- **Source redistribution**: keep the root `LICENSE`, copyright notices, source-file headers and third-party license notices; when modifying third-party files, keep the original notices and state the changes.
- **Binary and model distribution**: ship this repository's license and third-party notices with the package; if Release assets contain third-party libraries or models, attach their full license texts and attribution as required upstream.
- **Commercial / closed-source distribution**: you may use the original parts after retaining the copyright and license notices; if GPL/LGPL/proprietary third-party files are included, check their obligations item by item and replace them or obtain a license first.
- **Patents and standards**: where codecs, algorithms, models or industry standards are involved, the repository license grants no patent license; perform your own FTO / patent assessment before commercial distribution.
- **No warranty**: the software is provided "as is", without warranties of merchantability, fitness for a particular purpose or non-infringement; use at your own risk.
- **Conclusion**: if you cannot accept any residual risk above, replace the relevant components, obtain a license, or stop using or distributing the project.
