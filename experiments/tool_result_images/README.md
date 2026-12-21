# Images in tool results

**Experiment 51, 17 Dec 2026. Claude Code 2.1.334 (npm's `@anthropic-ai/claude-code-darwin-arm64`, the version on Nick's TV) and 2.1.345.**

## Question

When the package plants a `tool_result` holding an image, or ends on one, does Claude Code pass the image to the model unchanged, resize it, or drop it?

## Method

`../probes/bin/make_frames.dart` writes two 960×540 PNGs of about 740 KB each, a red circle on blue and a yellow triangle on green, with light noise. That is the size of the screenshots lg-tv's game tool sends. `../probes/bin/tool_result_image_probe.dart` asks through the package with these messages:

- a planted call, `toolu_01`, whose result carries frame 1;
- a second call, `toolu_02`;
- a question that is `toolu_02`'s result, carrying frame 2.

`claude` ran against `../probes/bin/capture_api_request.dart`, through a script that sets `ANTHROPIC_BASE_URL`. Each image block in the captured request was compared with the file's base64. One more run, on 2.1.345 only, put a 3000×2000 PNG where frame 1 was.

## Result

- On both versions, both images reach the model's request byte for byte. Each arrives as an `image` block with a `base64` source and `media_type: image/png`, after the result's text and inside its `tool_result`, in the planted result as in the question.
- The 3000×2000 PNG also arrives unchanged, so Claude Code does not resize images it is given on stdin. Any downscaling is the API's.
- The contract test now checks this on every Claude Code it is run against: two PNGs of 300 KB, one planted and two in the question, must arrive unchanged and in order. It passes on 2.1.334 (9 of 9) and 2.1.345. It fails when the package writes only the first image.

## Real model, 21 Dec

`PROBE_TOKEN` set to a seat token, `claude` 2.1.352, three runs: each time the model named frame 1 a red circle on blue and frame 2 a yellow triangle on green. Each time it also said the question inside the second tool result came from the tool's output rather than the user, so it did not treat it as a request; it answered anyway. Put instructions in the system prompt or a user turn, not in a tool result's text.

## Package

`ToolResultBlock` takes `images`, a list of `ToolResultImage` (0.4.0).

## Unchecked

- The Messages API's own limits on images in one request: experiment 52, in `../many_image_results/`.
- JPEG, GIF and WebP through Claude Code. Only PNG was sent.

## Raw

Not kept: each captured request is several megabytes of base64. To reproduce, from `../probes`:

1. Run `dart run bin/make_frames.dart <dir>`.
2. Start `dart run bin/capture_api_request.dart <cap>`.
3. Point a wrapper `claude` at the port it prints.
4. Run `dart run bin/tool_result_image_probe.dart <wrapper> <work> <dir>/frame1.png <dir>/frame2.png`.
