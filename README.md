# Aster Group iOS

An independently implemented iOS AI assistant and multi-persona group-chat app. The group-chat, persona, and `SOUL / MEMORY / USER` system are original project features. The goal is feature parity with the referenced app, while using a separate implementation and not copying its source code or assets. This repository does not depend on OpenMinis.

## Current milestone

- Native Xcode iOS app target (`AsterGroup.xcodeproj`) plus Swift Package core
- SwiftUI home, group room, editable room membership/title, and persona editor (`SOUL`, `MEMORY`, `USER`)
- Room participant selection capped at ten; create, edit, and delete rooms
- Room transcript export as plain text

- Persistent room chat history is sent as conversation context on follow-up turns
- Multiple named provider profiles; API keys stay separately in Keychain
- Each persona can select a saved provider profile or follow the active default
- OpenAI-compatible, Anthropic Messages, and Gemini streaming adapters
- Provider connection test button with a bounded probe response
- Named model groups with ordered provider routing; personas can select a model group
- Failed persona replies are marked separately and can be retried individually
- Native in-app browser with persisted multi-tab navigation and address/search bar
- Browser User-Agent override, cookie/site-data clearing, and browser settings screen
- Native terminal screen with persistent command history and safe built-in commands
- OAuth configuration UI for public clients, Authorization Code + PKCE, state validation, Keychain tokens, refresh flow, provider-specific parameters, and account removal
- Registered `astergroup://oauth/callback` app URL scheme
- Local folder mounts via Files picker with bookmark-based access, text preview, and text-file creation

> Generic OAuth requires each provider to support native public clients with PKCE and this redirect URI. Provider-specific login APIs may need dedicated adapters. OAuth sign-in has not yet been validated against real provider credentials.
- Markdown skills import, enable/disable, delete, safe file access, and bounded prompt injection
- JSON backup and restore for personas, rooms, messages, skills, and memories; restore requires confirmation

> Source milestone only: this environment has no Xcode/iOS SDK, so the app has not been compiled or simulator-tested here. OAuth, full model-group routing, browser, terminal, mounts, and Tailscale are still outstanding. Backups intentionally exclude provider settings and API keys. No IPA is built or claimed.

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
2. Open `AsterGroup.xcodeproj` and select the AsterGroup scheme.
3. Select an iOS 17+ simulator or device and build/run. Set your own signing team for a physical device.
4. `Package.swift` also exposes the independent core and app prototype targets for Swift Package workflows.

## Roadmap

1. Convert the prototype into a real Xcode iOS app target and add UI/unit tests
2. Finish persistent rooms, message history, persona lifecycle, and group stop/cancel
3. Provider configuration, Keychain storage, streaming protocol adapters, retries, and fallback
4. OAuth flows and complete model-group routing
5. Memory search, retention controls, and UI/unit tests
6. Browser, terminal, mounts, networking/Tailscale, and remaining native integrations
7. CI validation, accessibility/localization, and signed release workflow (signing credentials remain with the owner)

Never commit API keys, provisioning profiles, or signing certificates.
