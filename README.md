# Aster Group

An independent iOS-native implementation of a multi-persona AI group-chat client.

This project is a clean-room rewrite. It does not copy implementation code, artwork, branding, or private assets from other applications. It is based only on publicly observable product requirements: concurrent persona replies, persona-specific SOUL/MEMORY/USER documents, reusable provider/model profiles, streaming responses, and local-first storage.

## Planned feature set

- iOS 17+ SwiftUI application
- One-to-one chat and multi-persona group chat
- Up to ten personas per room
- `@persona` targeted dispatch and all-persona dispatch
- Concurrent streaming replies with per-persona cancellation
- Persona editor: SOUL, MEMORY, USER
- Provider profiles for OpenAI-compatible, Anthropic, and Gemini protocols
- Model groups with fallback routing
- Local encrypted configuration and chat history
- Skills installed from Markdown packages
- Search, export/import, accessibility, localization, and offline drafts
- Optional browser, terminal, notifications, reminders, and health integrations

## Architecture

- `AsterGroupCore`: platform-neutral models and orchestration
- `AsterGroupApp`: SwiftUI screens and navigation (next phase)
- `AsterGroupNetworking`: protocol adapters, SSE parsing, retry/fallback
- `AsterGroupPersistence`: SwiftData models and Keychain-backed secrets
- `AsterGroupSkills`: skill manifest, validation, installation, sandbox policy

## Important scope note

A full iOS application of this scope is a substantial project rather than a single-file copy. The repository is being built in milestones so each milestone is reviewable and testable. The current milestone contains the independently designed domain layer for personas, rooms, mentions, and concurrent streaming.
