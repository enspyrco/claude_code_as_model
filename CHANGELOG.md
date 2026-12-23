# Changelog

## 0.4.3

- **Fix:** a tool the model calls by its own name, without the `mcp__tools__`
  prefix it is offered under (`see_tv_screen` for
  `mcp__tools__see_tv_screen`), is proposed as that tool. It ended the run
  as `toolNotOffered`. Claude Code answers such a call itself with a
  `No such tool available` error and asks the model again without waiting
  for permission, so the proposal ends as soon as the model's message does,
  without waiting for the rate limits. A name that is neither form of an
  offered tool still ends the run as `toolNotOffered`.

## 0.4.2

- **Fix:** the line logged when a run does not end in a whole answer says
  how it ended and who ended `claude`. It was `claude code exited -9:`,
  and since the package kills `claude` to settle most runs, the exit code
  was nearly always -9 and read as a kill from outside. Now it leads with
  the result and its why, then whether the package stopped `claude` or it
  exited by itself, with the exit code and stderr as before:
  `run ended, api failed (unknown, status 400): claude: API Error: 400
  captured; claude code stopped by the package, exit -9`.

## 0.4.1

- **`Answered` and `ToolsProposed` say when images were removed.** When
  the API cannot process an image, as when a request holds more than 20
  images and one has a side over 3,000 px, Claude Code removes it, says so
  with a `media_removed` message, and asks again; the model then answers
  without it. Until now the package dropped that message once the retry
  began, so the result looked whole. `mediaRemoved` is now the
  `MediaRemovalReason` Claude Code gave (`unprocessable`, or `unknown` for
  a reason this code has never seen), and null when nothing was removed.
  Claude Code sends one message however many images it removed, and names
  none of them (experiment 52).

## 0.4.0

- **`ToolResultBlock` takes `images`**, so a tool can answer with a
  screenshot. Each is a `ToolResultImage`, made with `fromBytes` or
  `fromBase64`, whose `ToolResultImageFormat` (PNG, JPEG, GIF or WebP) is
  read from the image's own first bytes, never told. They are written after
  the text, as Messages API image blocks with a base64 source, and count in
  `==` and `hashCode`. A result with no images is written as before.
  Claude Code 2.1.334 and 2.1.345 pass them to the model byte for byte,
  planted or last, at any size (experiment 51); the contract test checks it.
- **Breaking:** `ToolResultBlock`'s constructor is no longer `const`: it
  copies `images`, so a block cannot change after it is made.
- **Breaking:** a token file is a credential, not a sign-in, so the names
  say so. `ClaudeCodeSignIn` is `ClaudeCodeCredential`, its library is
  `claude_code_credential.dart` (still exported by the package), and
  `ClaudeCodeSetup.signIn` is `credential`. The file's wire kind,
  `claude-code-setup-token`, is unchanged, so no credential file changes.

## 0.3.1

- **Fix:** model output holding a lone surrogate or a noncharacter (such
  as U+FDD0), written raw or as a `\u` escape, is kept, with U+FFFD in
  place of each such character. On checked_json 0.7, 0.3.0 refused the
  whole line instead: a text delta was dropped from the reply, a result
  line went missing so the run timed out, and a tool call's input came
  back as `{}`. The sign-in file is still read strictly. Needs
  checked_json ^0.7.5.

## 0.3.0

- **Breaking:** depends on `checked_json` ^0.7.0, not ^0.6.0. Its
  `JsonObject` is in this package's API (`ClaudeTool.inputSchema`,
  `ToolCall.input`), so callers move to 0.7 with it. 0.7 sorts every
  object's keys and holds a whole double like `2.0` as the int `2`, so
  a tool schema reaches `claude` with its keys sorted; the contract test
  passes on Claude Code 2.1.345.

## 0.2.0

This is the code first published as 0.1.1, which is retracted: it breaks
callers, so it needs a minor version.

- **Breaking:** the system prompt goes to Claude Code in the package's
  `initialize` request, where Anthropic's Agent SDK puts it, not in a
  file named by `--system-prompt-file`. So the prompt never touches disk,
  and `claude` is given two arguments fewer. The model's request is
  byte-identical on Claude Code 2.1.311 and 2.1.332 (experiment 50).
- **Breaking:** `ClaudeCodeLauncher.arguments` no longer takes
  `systemPromptFile`.
- **Breaking for test fakes:** a fake `claude` that reads the system
  prompt from the `--system-prompt-file` file, or waits for that flag,
  now reads the prompt from the `systemPrompt` list in the first line on
  its stdin, the `initialize` control request.

## 0.1.0

The first release as `claude_code_as_model`. Until now the package was
`claude_code_runner`, whose last release was 0.3.1; its history is below.
The new name says what it is: Claude Code used as a model, with turns in
and a reply or proposed tool calls out, not an agent being run.

- Depend on `claude_code_as_model` and import
  `package:claude_code_as_model/claude_code_as_model.dart`.
- `ProcessRunner` is now `RunProcess`.
- Failure reasons and log lines say "the package" where they said "the
  runner". The ids of its control requests are `request-N`.

The rest is what changed since `claude_code_runner` 0.3.1:


- An API failure that Claude Code prints before the last message is
  written now fails the run as `FailureReason.askedBeforeEveryMessage`,
  with the alarm, where 0.3.0 gave `ApiFailed` with `asked` false. 0.3.0's
  reason, that some failures are raised before any request is sent, does
  not hold here: experiment 45 found a signed-out Claude Code acknowledges
  appended messages as usual and fails only after the question, since an
  appended message sends no request. A failure before the question
  therefore means Claude Code asked the model about an appended message.
- `ApiFailed.asked` is removed: an `ApiFailed` is always after the
  question.
- Claude Code 2.1.112 is no longer supported. `ClaudeCodeFlags` and
  `ClaudeCodeFlags.forVersion` are removed, and so is
  `ClaudeCodeLauncher(flags:)`: every `claude` gets `--restricted` and
  `--safe-mode`, and a run ending in tool calls always waits
  `rateLimitWait` for the rate limits. `ClaudeCodeVersion.supported` says
  whether a version is one the package supports, 2.1.311 or later, and
  `ClaudeCodeVersion.oldestSupported` is that version.
- The package's MCP server is declared in an `initialize` control request,
  the first line `claude` is written, as the Agent SDK does, and no longer
  with `--mcp-config`. The request carries the server's handshake, so a
  Claude Code that takes it (2.1.332) connects without asking the package
  anything; one that doesn't (2.1.311) shakes hands over MCP as before,
  which the package still answers, and the package logs that it did.
  `FailureReason.toolsNeverListed` is replaced by
  `FailureReason.initializeUnanswered`.
- A test tagged `claude` reads the installed Claude Code's binary for its
  API error categories and causes, and names any the package does not know.
  2.1.311 sends 30 of the 41 causes, 2.1.332 all 41.

# claude_code_runner

## claude_code_runner 0.3.1

- A reply that stops for `max_tokens` or a full context window ends the run
  there, as `Answered` with `stop: AnswerStop.cutOff` and the text the
  model gave. Claude Code would otherwise ask the model to continue, with a
  user message of its own, and its result would hold only the
  continuation: 0.3.0 gave that continuation as a finished answer, though
  `onText` had been given both parts, and a kept `claude`'s history held a
  message `held` did not. Experiment 44's `once-max-tokens` and
  `max-tokens` recordings now end `Answered` with the cut text, where they
  ended `Answered` with only "done" and `ApiFailed(maxOutputTokens)`.

## claude_code_runner 0.3.0

- A run whose API call fails in a way Claude Code's retries don't fix is
  the new `ApiFailed`, where 0.2.3 gave `Failed(claudeCodeError)` with only
  Claude Code's text. It carries Claude Code's `category` (its `error`, an
  `ApiErrorCategory`), the specific `cause` (its `api_error`, an
  `ApiErrorCause` of the 41 its 2.1.332 schema lists, or null), the HTTP
  `status`, the text as `why`, and `asked`. Its `kind`, an
  `ApiFailureKind`, says whether the same conversation may work later
  (`temporary`), needs a change outside it (`setup`), or needs a change to
  it (`conversation`). Experiment 44 recorded the lines; the tests replay
  each one.
- `RunResult` has a new subtype, so a `switch` over every result needs a
  case for it.
- Claude Code's message for an API failure is no longer read as the model
  speaking. Claude Code documents some failures as raised before any
  request is sent, so one printed while messages are appended fails the
  run with `asked` false, and doesn't raise the `askedBeforeEveryMessage`
  alarm.
- `FailureReason.claudeCodeError` remains for an error result with no such
  message.

## claude_code_runner 0.2.3

- `ClaudeCodeSetup.effort` starts `claude` with `--effort`: a
  `ClaudeCodeEffort` of the flag's five levels (`low`, `medium`, `high`,
  `xhigh`, `max`), or null, the default, for the model's own. It is part of
  the setup's equality, so a `claude` started at one effort is never taken
  for a setup with another. Experiment 43 found that Claude Code sends it
  only to models that take it, lowers a level a model lacks without a
  warning, and on 2.1.112 ignores it for the 5.5 models. A level the flag
  doesn't list, such as `ultra`, makes 2.1.112 refuse to start, so the type
  can't hold one.

## claude_code_runner 0.2.2

- Follows Claude Code when the API overloads mid-reply (experiment 42). A
  message that ends with no `message_delta` was abandoned. If Claude Code
  then asks the model again from the start, the run follows it, and the new
  `onTextRetracted` callback says the text given to `onText` so far is not
  part of the answer. A retry without streaming that answers in text is
  answered from Claude Code's result. When it asks the model to continue
  the blocks it kept, or retries without streaming and the reply calls
  tools, the run stops with the new
  `FailureReason.replyRepairedAfterOverload`, where 0.2.1 failed with
  `toolsWithoutToolUse` or waited until its deadline.
- `FailureReason` has a new value, so a `switch` over every value needs a
  case for it.

## claude_code_runner 0.2.1

- A seat over its limit is `Refused` from Claude Code's own message alone,
  whose `api_error` is `usage_limit_reached` and whose `api_error_params`
  carry the limits. It no longer needs a rejecting `rate_limit_event` before
  the error, so a refusal whose rate limit comes late, or not at all, is no
  longer a `Failed` run. When both come, the `rate_limit_event`'s limits are
  used, since only they say each window's use.

## claude_code_runner 0.2.0

- Requires `checked_json` ^0.6.0. `JsonObject` appears in the public API
  (`OfferedTool.inputSchema`, a tool call's `input`), so callers move to
  checked_json 0.6.0 with it.
- A tool call whose input names a key twice now stops with "a key named
  twice in one object", without repeating the key the model wrote.

## claude_code_runner 0.1.0

- First release: the part of `is_claude_code_driver` that runs Claude Code,
  with its own types and no intersyntactic in it.
- `runConversation`, `WaitingClaude` and `AnsweredClaude`, a typed
  `RunResult` (`Answered`, `ToolsProposed`, `Refused`, `Failed`,
  `DeadlineHit`), rate limits, thinking tokens, raw output, and the
  tokens-left line switch.
