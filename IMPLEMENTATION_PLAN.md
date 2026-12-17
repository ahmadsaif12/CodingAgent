# Implementation Plan - 6 Issues

## ISSUE 1: Remove Two Sidebar Labels Only
- **Root cause**: "My Image" and "Ledgers" labels may exist in earlier versions or need verification
- **Files to check**: `lib/features/chat/widgets/conversation_sidebar.dart`
- **Action**: Verify labels are absent; ensure profile avatar remains visible
- **Status**: Labels not found in current codebase - verify and ensure they stay absent

## ISSUE 2: Add ChatGPT-Style Microphone
- **Root cause**: Microphone functionality exists but needs enhancement (speech_to_text package present but needs proper integration)
- **Files to modify**: `lib/features/chat/widgets/chat_input.dart`
- **Dependencies**: `speech_to_text` already in pubspec.yaml
- **Action**: Enhance _ChatInputState with proper permission handling, recording indicator, stop capability, and editable text
- **Key requirements**:
  - Microphone icon beside message input
  - Actual speech-to-text functionality
  - Convert speech to editable text
  - Allow review/edit before sending
  - Permission handling with graceful denial
  - Recording indicator while listening
  - Stop recording capability
  - Handle microphone errors and unsupported devices
  - Do NOT auto-send recognized speech
  - Keep existing send button functionality

## ISSUE 3: ChatGPT-Style Code Writing Experience
- **Root cause**: Code blocks exist but need enhancements for ChatGPT-like experience
- **Files to modify**: `lib/features/chat/widgets/code_block.dart`, `lib/features/chat/widgets/message_bubble.dart`
- **Dependencies**: `flutter_highlight` already in pubspec.yaml
- **Action**: Improve code block display with proper language labels, copy code, ensure monospaced fonts, horizontal scrolling, and better Markdown rendering
- **Key requirements**:
  - Syntax highlighting for programming languages
  - Display language names in code block headers
  - Copy Code functionality
  - Copy All functionality where appropriate
  - Monospaced fonts for code
  - Preserve indentation and line breaks
  - Horizontal scrolling for long code lines
  - Proper Markdown rendering (headings, paragraphs, lists, tables)
  - Code blocks visually distinct from normal chat messages
  - Code formatting works on small mobile screens

## ISSUE 4: Update Without Manual Reinstallation
- **Root cause**: Update mechanism exists (AppUpdater) but needs proper integration and version checking
- **Files to modify**: `lib/core/update/update_prompt.dart`, `lib/core/update/app_updater.dart`, `lib/core/config/app_config.dart`
- **Dependencies**: AppUpdater library, package_info_plus, Dio
- **Action**: Ensure version checking works, update prompts appear, download progress shown, installation handled properly
- **Key requirements**:
  - Application version checking
  - Notify users when update available
  - Update Now / Later buttons
  - Download progress display
  - Handle download failures and network interruptions
  - Preserve user authentication and data
  - Android: Google Play In-App Updates or secure APK update flow
  - iOS: App Store update mechanism

## ISSUE 5: Fix Reload More / Pagination
- **Root cause**: Pagination implementation needs improvement for proper offset/cursor-based loading
- **Files to modify**: `lib/services/chat_service.dart`, `lib/providers/chat_provider.dart`, `lib/features/chat/chat_screen.dart`
- **Action**: Implement proper pagination with page numbers/offsets, prevent duplicates, preserve scroll position, loading indicator, "no more messages" message, retry functionality
- **Key requirements**:
  - Proper pagination (page numbers/offsets/cursors)
  - Load additional records when requested
  - Prevent duplicate records
  - Preserve current scroll position
  - Loading indicator during requests
  - Message when no more records available
  - Network failure handling
  - Retry functionality
  - Prevent multiple simultaneous requests
  - Chat history: load older messages, keep visible messages in place, avoid sudden scrolling

## ISSUE 6: Fix Logout Button
- **Root cause**: Logout implementation exists but needs verification for complete token clearing and navigation
- **Files to modify**: `lib/providers/auth_provider.dart`, `lib/services/auth_service.dart`, `lib/features/auth/auth_screen.dart`, `lib/features/profile/profile_screen.dart`
- **Action**: Verify logout clears all tokens, session state, local storage; navigate to login; prevent back button from reopening authenticated screens
- **Key requirements**:
  - Logout button responds correctly
  - Clear authentication tokens
  - Clear session-related local storage
  - Clear authenticated user state
  - Clear sensitive user-specific cached information
  - Navigate to login screen after successful logout
  - Prevent access to authenticated screens after logout
  - Prevent Android back button from reopening authenticated screens
  - Ensure logout works after restarting application
  - Handle API logout failures appropriately