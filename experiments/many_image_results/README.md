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

## Package

Unchanged. A caller sending more than 20 images should keep each side to 3,000 px or less. The package could check this before sending, since it holds the bytes.

## Unchecked

- A mix of sizes: whether Claude Code removes only the listed images and keeps the rest. The 400 lists paths one by one, which suggests so.
- Whether a later turn, with the same history planted again, pays the failed upload again. Each package run starts a new Claude Code, so it probably does.
- Why the relayed run took about 11 minutes when the first took about 1.

## Raw

`raw/first_request_400.json` is the API's answer to the first request. `raw/retry_request_images_removed.json` is Claude Code's retry, with system blocks cut to 200 characters. The requests with images are 18 MB each and not kept.
