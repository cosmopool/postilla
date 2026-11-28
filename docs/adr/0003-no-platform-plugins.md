# No platform plugins: one own channel for audio

Everything the app asks of the operating system goes through its own platform channel in Swift and Kotlin, with no plugin packages; today that is only the `audio` channel for narration, plus the `path_provider` package to find the app support folder (ARQ-73). Plugins would have been faster to adopt, but each one brings dependencies, hides the native call, and breaks on its own schedule; a channel per need keeps the system boundary small and visible in the code.
