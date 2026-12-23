# Many images in one conversation

**Experiment 52, 21 Dec 2026. Claude Code 2.1.352, `claude-haiku-5-5`, on a Claude seat.**

## Question

The Messages API takes at most 20 images per request with a side over 3,000 px; above 20, every image must keep each side to 3,000 px or less ([vision docs](https://platform.claude.com/docs/en/build-with-claude/vision), Request limits). Claude Code sends the whole history on every turn. When a conversation holds more than 20 image tool results, does Claude Code trim or resize the old ones, does the run fail, or something else?

## Method

`../probes/bin/many_image_results_probe.dart <claude> <work> <count> <width> <height>` draws `count` PNGs, each a flat background in one of seven colours with a white disc, plants `count - 1` screenshot calls whose results carry one each, and asks with the last call's result carrying the last frame. The system prompt asks for the background colour of the first and last frame, so the answer shows whether the model saw them.

1. 25 frames of 3840×2160 against `../probes/bin/capture_api_request.dart`, which saves each request and answers 400.
2. On a real model: 25 frames of 3840×2160, 25 of 1920×1080, and 20 of 3840×2160.
3. 25 frames of 3840×2160 again, through `../probes/bin/relay_api_request.dart`, which passes each request to the API and saves it with the response.

## Result

- **Claude Code sends every image unchanged.** The captured request holds all 25, and their base64 adds up to exactly what the probe made (18,070,624 characters). Nothing is trimmed or resized.
- **20 frames at 4K, and 25 at 1080p:** the model names both colours correctly.
- **25 frames at 4K: the run does not fail, but the model sees none of them.** The API answers 400 `invalid_request_error`, `error_code: image_dimensions_too_large`, and lists the path of every oversized image (`raw/first_request_400.json`). Claude Code retries at once with each listed image replaced by the text `[Image removed: the API could not process this image (its longest side is over 3000 pixels). Do not retry reading it. If you need to inspect it, use a shell command instead.]` (`raw/retry_request_images_removed.json`, 25 such blocks, no images). That retry succeeds, the model says it could not read the frames, and the package returns `Answered`. Nothing in the result says images were removed.
- So past 20 images, one frame over 3,000 px on a side costs a failed upload of the whole history, and a turn on which the model is blind to the images the API listed. In this run that was all of them.
- Aside, as in `../tokens_reminder_switch/`: the captured requests carry `role: system` messages mid-conversation ("tokens left" notes); after the stand-in's third 400, Claude Code folds them into the tool results as text. Both shapes carry all 25 images.

## Mixed sizes and what Claude Code says, 22 Dec

- **Only the oversized images are lost.** 25 frames, the first 3 at 3840×2160 and the rest 1920×1080, through the relay: the API's 400 lists just those 3 paths, Claude Code's retry holds the other 22 images and 3 `[Image removed: …]` notes, and the model names frame 25's colour but not frame 1's.
- **Claude Code says so on stdout,** before it asks again, with an assistant line of its own (model `<synthetic>`): `is_api_error_message: true`, `error: "invalid_request"`, `api_error: "media_removed"`, `api_error_params: {media: "image", media_reason: "unprocessable"}`. One line for 3 removed images, as for 1; it names none of them. The run's result is a success.
- **Claude Code has no check of its own before sending.** The 2.1.352 binary matches the API's 400 message (`At least one of the image dimensions exceed max allowed size(?: for many-image requests)?: \d+ pixels`) and writes the note in each image's place. The message is not the only signal: in `test/claude_code_contract_test.dart`, a 400 whose message it cannot match still has the images removed when `details` carries both `error_code` and `paths`, and not when it carries only one. It also holds `media_budget_exceeded`, `image_unprocessable` and `unsupported_by_model` (a PDF a model cannot read), unseen on the wire here. The Agent SDK's JavaScript has none of these; it runs the same binary.

## Package

0.4.1: `Answered.mediaRemoved` and `ToolsProposed.mediaRemoved` carry the `media_reason` Claude Code gave, as a `MediaRemovalReason`, and are null when nothing was removed. Until then the package dropped the line when the retry began. A caller sending more than 20 images should still keep each side to 3,000 px or less: the field says the model went without them, after the failed upload.

## Unchecked

- Whether a later turn, with the same history planted again, pays the failed upload again. Each package run starts a new Claude Code, so it probably does.
- The other removal reasons, on the wire.
- Why the relayed run took about 11 minutes when the first took about 1.

## Raw

`raw/first_request_400.json` is the API's answer to the first request. `raw/retry_request_images_removed.json` is Claude Code's retry, with system blocks cut to 200 characters. The requests with images are 18 MB each and not kept.
