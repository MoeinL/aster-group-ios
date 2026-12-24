# Aster Group iOS

A clean-room native SwiftUI app for multi-persona AI group conversations. Independent visual identity and implementation; no third-party app code or assets are copied.

## Current milestone

- SwiftUI home, group room, and persona editor (`SOUL`, `MEMORY`, `USER`)
- Local persona and room persistence
- Three starter personas; add, edit, and remove personas
- Up to ten persona slots in the UI plan
- `@Persona` dispatch logic and initial chat interaction shell
- Core domain package with concurrent streaming orchestration interfaces

> This milestone is a UI and domain prototype. Replies in the group screen are clearly placeholder text; no model provider is connected yet. No IPA is built or claimed.

## Open in Xcode

1. On a Mac with Xcode 15 or newer, clone this repository.
2. Open the repository folder or `Package.swift` in Xcode.
3. Add the `AsterGroupApp` executable sources to a standard iOS App target (SwiftUI lifecycle, iOS 17 deployment target). Swift Package executables are useful for prototyping but an iOS IPA needs a signed Xcode application target.
4. Build and run on an iOS 17+ simulator/device.

## Roadmap

1. Xcode project, iOS app lifecycle, and UI tests
2. Provider setup and Keychain secret storage
3. OpenAI-compatible streaming, cancellation, retries, and model fallback
4. Anthropic and Gemini adapters
5. Persisted conversation history and message search
6. Skills, browser, terminal, integrations, accessibility, localization
7. CI validation and signed release workflow (signing credentials remain with the owner)

Never commit API keys, provisioning profiles, or signing certificates.
