# Aster Group iOS

An independently implemented iOS AI assistant and multi-persona group-chat app. The group-chat, persona, and `SOUL / MEMORY / USER` system are original project features. The goal is feature parity with the referenced app, while using a separate implementation and not copying its source code or assets. This repository does not depend on OpenMinis.

## Current milestone

- SwiftUI home, group room, and persona editor (`SOUL`, `MEMORY`, `USER`)
- Local persona and room persistence
- Three starter personas; add, edit, and remove personas
- `@Persona` dispatch logic and initial chat interaction shell
- Core domain package with concurrent streaming orchestration interfaces

> This is currently a UI and domain prototype. Replies are placeholder text. Provider connections and the full feature set are not implemented yet. No IPA is built or claimed.

## Feature-parity target

- Multi-persona rooms with up to ten concurrent participants, `@name` targeting, streaming, and stop/cancel controls
- Independent editable persona SOUL, MEMORY, and USER documents; create, clone, edit, and delete personas
- Reusable provider configurations and model groups, per-persona model selection, retries, and automatic fallback
- OpenAI-compatible Chat Completions / Responses APIs, Anthropic Messages, and Gemini, with supported API-key and official OAuth sign-in flows
- Persistent chat history, global and per-day memory, skills import/management, and assistant settings
- Integrated terminal, multi-tab browser, cookie/user-agent controls, local file access, network mounts, and Tailscale support
- Native iOS integrations, accessibility, localization, backup/restore, and reliable release automation

The list is a parity target, not a claim that these modules are already implemented. Each subsystem will be independently designed and tested; upstream implementation code and assets will not be copied.

## Open in Xcode

1. On a Mac with Xcode 15 or newer, clone this repository.
2. Open the repository folder or `Package.swift` in Xcode.
3. Add the `AsterGroupApp` sources to a standard iOS App target (SwiftUI lifecycle, iOS 17 deployment target). The current package executable is a prototype target; a signed IPA requires a standard Xcode iOS application target.
4. Build and run on an iOS 17+ simulator/device.

## Roadmap

1. Convert the prototype into a real Xcode iOS app target and add UI/unit tests
2. Finish persistent rooms, message history, persona lifecycle, and group stop/cancel
3. Provider configuration, Keychain storage, streaming protocol adapters, retries, and fallback
4. OAuth flows, model groups, and backup/restore
5. Memory and skills systems
6. Browser, terminal, mounts, networking/Tailscale, and remaining native integrations
7. CI validation, accessibility/localization, and signed release workflow (signing credentials remain with the owner)

Never commit API keys, provisioning profiles, or signing certificates.
