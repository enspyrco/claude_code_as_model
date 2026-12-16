# sdk_reference_recording

How Anthropic's own client, the TypeScript Agent SDK, drives Claude Code, recorded line for line beside the package asking the same question, against the stand-in API. First run on 12 Dec 2026 on Claude Code 2.1.332 with `claude_code_runner` 0.3.1. The recording in `raw/` is the rerun of 15 Dec 2026: Claude Code 2.1.345, `@anthropic-ai/claude-agent-sdk` 0.3.346 and `claude_code_as_model` 0.2.0 (published first as 0.1.1, since retracted). Experiment 47 in [experimental-results.md](../experimental-results.md).

The package is a Dart client for the same stdin/stdout protocol the SDK speaks, with a stricter contract: it plants a history, asks once and stops at the first tool calls, where the SDK lets Claude Code run the loop. Until now, what the official client does was read from type files and the binary. This records it, so each new Claude Code or SDK version can be rerun and diffed.

## Method

[`../probes/bin/recording_claude.dart`](../probes/bin/recording_claude.dart) stands in for `claude`. It starts the real one with the same arguments and environment, passes every line through, and writes a record: the arguments and environment it was given (secret-looking values and `PATH` blanked), then each `in`, `out` and `err` line with its time. The package ends `claude` with SIGKILL, which can't be passed on, so the client starts a script that runs the recorder in the background; the recorder kills the real `claude` once the script is gone, and holds its stdin open until then, so the kill never reaches `claude` as the end of its input.

`run.sh <sdk|claude_code_as_model>` starts a fresh stand-in API whose first reply that offers tools calls `mcp__tools__read_note` twice and whose later replies say "done". A request offering no tools, such as a session title, is answered "done" and not counted. Then:

- `sdk`: [`sdk/ask.mjs`](sdk/ask.mjs) calls `query()` with the system prompt, model, a `read_note` tool on an SDK MCP server named `tools`, no built-in tools (`tools: []`), a `canUseTool` that allows everything, and an environment of only `PATH`, `HOME` and `CLAUDE_CONFIG_DIR`. Everything else is the SDK's default. `SDK_EXTRA_ENV` (a JSON object) adds to that environment and `SDK_EXTRA_ARGS` passes `extraArgs`, for reruns that change one thing.
- `claude_code_as_model`: [`../probes/bin/ask_through_claude_code_as_model.dart`](../probes/bin/ask_through_claude_code_as_model.dart) asks this package the same question with the same system prompt, model and tool. The recording in `raw/` was made with `claude_code_as_model` 0.2.0.

The SDK script is JavaScript because the SDK is; everything else is Dart. `sdk/node_modules` is not committed: `run.sh sdk` installs the pinned version.

## Files

| file | what |
|---|---|
| `raw/<side>.record.jsonl` | what passed between the client and `claude` |
| `raw/<side>.api.jsonl` | the requests the stand-in received |

## Findings

**1. Starting `claude`.** The SDK gives eight arguments: `--output-format stream-json --verbose --input-format stream-json --model=… --permission-prompt-tool=stdio --tools=`. No `-p`, no `--mcp-config`, no system prompt argument, no `--setting-sources`. The package gives 20; `claude_code_runner` 0.3.1 gave 24, two of them for `--mcp-config` and two for `--system-prompt-file`. The SDK adds `CLAUDE_CODE_ENTRYPOINT=sdk-ts`, `CLAUDE_AGENT_SDK_VERSION`, `CLAUDE_CODE_SDK_READS_SESSION_STATE=1` and `BUN_ENABLE_CRASH_REPORTING=0` to the environment.

**2. Both clients' first line is an `initialize` control request** carrying the system prompt and, for each SDK MCP server, its `initialize` result and its whole tool list (`sdkMcpServerManifests`). So `claude` never asks either client to list tools: under the SDK the only MCP messages are the two `tools/call`s, and under the package there are none, since it stops at the proposal. The package took this from the SDK: the manifest in `claude_code_as_model` 0.1.0 (experiment 49), the system prompt in 0.2.0 (experiment 50). Under `claude_code_runner` 0.3.1, `claude` asked the package `initialize`, `notifications/initialized` and `tools/list` through `mcp_message`, and the package asked `mcp_status` twice. Two differences remain: the SDK writes its question straight after `initialize`, where the package waits for the answer and asks `mcp_status` once (the question went in at 141 ms); and the SDK's server says `listChanged` and gives each tool `execution.taskSupport`, where the package's says neither. Claude Code's answer to `initialize` lists every command, skill and agent it has.

**3. The user line.** The SDK writes `{"type":"user","session_id":"","message":…,"parent_tool_use_id":null}`; the package writes `{"type":"user","message":…}`. Claude Code takes both.

**4. Permission.** `claude` asks with `can_use_tool` (tool name, `mcp_server`, `display_name`, `permission_suggestions`, `tool_use_id`). The SDK answers `{"behavior":"allow","updatedInput":…,"toolUseID":…}`. The package never answers, by design.

**5. Requests the SDK's defaults add.** A `GET /api/hello`; a session-title request that sends the question to the model on the side, under its own system prompt, with a JSON schema output, which 2.1.345 sends twice, once before the main requests and once after with the same content, where 2.1.332 sent it once (three runs on 2.1.345, two on 2.1.332); and a `DeferredToolPlaceholder` tool in every main request, with the betas `inline-tools-2026-09-15` and `advisor-tool-2026-03-01`. The package's `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` and `ENABLE_TOOL_SEARCH=false` take these away; this is the first recording of what they take away under the SDK.

**6. The main request is otherwise the same:** model, `max_tokens`, adaptive thinking, effort `medium`, context management, the Agent SDK system prompt block and the caller's, cached alike, the same environment message. The billing header's entrypoint is `sdk-ts` for the SDK and `sdk-cli` for the package. The package's request ends its environment message with `<total_tokens>15000000 tokens left</total_tokens>`; the SDK's has no such line (finding 8).

**8. The tokens-left line is a feature flag** (experiment 48). Unless nonessential traffic is off, Claude Code fetches Anthropic's feature flags from Anthropic's own servers, even with the API pointed at the stand-in. Signed out, `tengu_lapis_anchor` comes back `"off"`, and the line goes. With the flags out of reach, Claude Code uses its built-in default: on, counting down from 15,000,000, for a model that supports it. Rerunning the SDK side with one change at a time, on 2.1.332:

| `SDK_EXTRA_ENV` | requests | with the line |
|---|---|---|
| none | 4 | 0 |
| `ENABLE_TOOL_SEARCH=false` | 4 | 0 |
| `CLAUDE_CODE_ENTRYPOINT=sdk-cli` | 4 | 0 |
| `CLAUDE_CODE_SDK_READS_SESSION_STATE=0` | 4 | 0 |
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` | 2 | 2 |
| `CLAUDE_CODE_TOTAL_TOKENS_REMINDER=padded-countdown` | 4 | 2 |

The four-request runs include `/api/hello` and the session title, which carry no line. So the SDK side of this recording is not sealed off from the network: its defaults reach Anthropic for flags.

**7. What `claude` prints back.** Under the SDK: `session_state_changed` lines marked `sdk_host_only` (from `CLAUDE_CODE_SDK_READS_SESSION_STATE`), whole `assistant` and `user` messages, and no stream events (the script didn't ask for partial messages). Under the package: stream events, `ui_invalidate` and `status`.

## Unchecked

- Planting, the package's own territory: the SDK never writes `shouldQuery`, so there is nothing to compare.
- The stand-in's tool calls give `file_path`, not the schema's `name`, so the SDK's tool rejected both inputs. It changes nothing above.
- Why 2.1.345 sends the session title twice.
- Versions other than 2.1.332 and 2.1.345. The point is to rerun this on each one.

## Scrub

`device_id` values in the `api.jsonl` files are `<device>`. The recorder itself blanks secret-looking variables and `PATH`. Temporary folders are left as they are: they name no person.
