# assistant

The on-device assistant shared by the calculator apps: the chat-model interface, the JSON
tool-call loop, a local-server model for computers, and the on-device Gemma model with its
download.

## Where it is offered (family rule, 2026-11-26)

- Every app shows MENU → Assistant on every platform.
- The on-device model (Gemma 4 E4B, downloaded once) is offered where `onDeviceModelSupported`
  is true. Today that is Android, iOS and macOS on arm64, Linux, and Windows x64.
- On a computer (macOS, Windows, Linux) the local-server model is offered too (an
  OpenAI-compatible address: llama-server, LM Studio, Ollama). Where the on-device model can't
  run, it is the only choice, with one line saying why, e.g. "The on-device model isn't
  available on this computer (Windows on ARM); use a model server on this computer instead."
