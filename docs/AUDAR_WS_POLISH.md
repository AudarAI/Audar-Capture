# Audar 实时转写 WS：AI 润色扩展（方案 A）

这份文档写给后端，内容是在现有 `wss://<host>/v1/speech/audio/transcriptions/ws` 协议上增加 AI 润色。

- **向后兼容**：不认识新字段的服务端会忽略它们，客户端照常拿 `final` 原文插入。
- **客户端实现**：`lib/services/stt/audar_stt_session.dart`。
- **测试用的模拟服务端**：`test/support/fake_audar_server.dart`。

现有协议（`ready` / `start` / `partial` / `segment` / `stop` / `final` / `error`、音频格式、关闭码、计费）保持不变，见接口文档。

## 1. 会话流程（新增部分加粗）

```
客户端                                         服务端
  │── 建立连接 (?token=stk_...&context=热词) ──▶│
  │◀──────────────────── {"type":"ready",...} ─│
  │── {"type":"start", **"polish":{...}**} ────▶│
  │── 二进制 PCM 帧 … ──────────────────────────▶│
  │◀──────────── partial / segment … ──────────│
  │── {"type":"stop"} ─────────────────────────▶│
  │◀──────────────────── {"type":"final",...} ─│   原文，照旧
  │◀──────── **{"type":"polished",...}** ──────│   润色结果（或 polish_error）
  │◀──────────────────────────── close 1000 ───│
```

## 2. 客户端 → 服务端：`start` 帧扩展

```json
{
  "type": "start",
  "polish": {
    "enabled": true,
    "mode": "dictation",
    "language": "zh",
    "app": {"name": "Slack", "bundle_id": "com.tinyspeck.slackmacgap"},
    "cursor": {"before_text": "…", "after_text": "…", "selected_text": "…"},
    "dictionary": ["Audar", "Speakly"],
    "instruction": null
  }
}
```

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `polish` | object | 否 | 缺省或 `enabled:false` 表示不润色，行为与现在完全一致 |
| `polish.enabled` | bool | 是 | 是否润色 |
| `polish.mode` | string | 否 | `dictation`（听写）\| `hands-free` \| `custom-instruction`，供提示词区分场景 |
| `polish.language` | string | 否 | 期望的输出语言或变体，如 `zh`、`zh-TW`、`en-GB`；缺省时跟随识别出的语言 |
| `polish.app` | object | 否 | 当前前台应用，用于调整语气（如聊天软件偏口语，邮件偏正式） |
| `polish.cursor.before_text` / `after_text` | string | 否 | 光标前、后的文本，**各 ≤ 2048 字符**，用于衔接上下文、选择标点和大小写 |
| `polish.cursor.selected_text` | string | 否 | 选中的文本，≤ 2048 字符 |
| `polish.dictionary` | string[] | 否 | 用户词典（专有名词），≤ 200 条；同样的词也可以通过 URL 的 `context` 参数影响识别 |
| `polish.instruction` | string\|null | 否 | 自定义指令（如「翻译成英文」「改成正式语气」），≤ 2000 字符；有值时按指令改写，而不只是润色 |

客户端只在用户开启「AI 润色」时发送 `polish`，并且只发送已经拿到的字段。当前 Flutter 版还没有原生光标读取能力，`app`/`cursor` 会缺省。

## 3. 服务端 → 客户端：新增帧

**`polished`**：润色结果。在 `final` 之后、关闭连接之前发送，**客户端用它替换 `final.text` 插入**。

```json
{"type": "polished", "text": "今天天气不错，我们出去走走吧。", "model": "audar-polish-1", "latency_ms": 640}
```

- `text`：最终要插入的文本。
- `model`、`latency_ms`：可选，用于排查问题。

**`polish_error`**：润色失败，此时 `final` 已经发出。客户端会改用 `final.text`。

```json
{"type": "polish_error", "code": 503, "message": "LLM unavailable"}
```

**`polished_delta`**（可选，后续再做）：流式润色，`text` 为截至目前的完整润色文本（替换、不追加）。客户端目前忽略它，以 `polished` 为准。

## 4. 服务端行为约定

1. 收到 `stop` 后，照旧先发 `final`（原文）。`final` 的语义不变，不支持润色的旧客户端不受影响。
2. 如果 `polish.enabled` 为真且 `final.text` 非空，对原文按上下文润色，然后发 `polished`，再以 `1000` 关闭连接。
3. `final.text` 为空（没有说话）时跳过润色，直接关闭连接。
4. 润色失败或超时时发 `polish_error`，再以 `1000` 关闭连接。不要发 `error`，因为识别本身已经成功了。
5. **时限**：从 `final` 到 `polished` 建议不超过 **8 秒**。客户端最多等 **10 秒**，超时就用原文并主动断开。
6. **隐私**：`cursor`、`app` 等上下文属于用户的私人文本，只用于这一次润色，不写入日志，也不持久化（除非用户另行同意）。
7. **计费**：润色可以单独按 token 计费，或者打包进转写费用，由后端决定。余额不足时，可以在 `ready` 之前用现有的 `402` 拒绝，或者跳过润色并发 `polish_error`（code 402）。

## 5. 客户端行为（已实现）

| 情况 | 客户端插入的内容 |
|---|---|
| 收到 `polished` | `polished.text` |
| 收到 `polish_error` | `final.text` |
| `final` 后 10 秒内没有 `polished` | `final.text`，客户端断开连接 |
| `final` 后直接关闭（服务端不支持扩展） | `final.text` |
| 未开启润色 | `final.text`（收到 `final` 即完成，不再等待） |
| 收到 `error`，或在 `final` 之前连接就被关闭 | 不插入，显示错误（1008 → 认证失败，402 → 额度不足，其他 → 识别失败） |

另外两点：
- **拼接**：客户端自己拼接各个 `segment` 作为原文：中日韩文字之间不加空格，其他语言用空格分隔。只有一个 `segment` 都没收到时，才退回使用 `final.text`。
- **音频**：客户端在本地把采集到的音频重采样成 16 kHz s16le。`ready` 和 `start` 之前录到的音频先缓存在本地，发完 `start` 再补发，避免句首丢字。
