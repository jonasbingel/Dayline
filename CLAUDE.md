# Dayline

- Build: `./build.sh` · Tests: `./build.sh test` · Render without a window: `build/Dayline.app/Contents/MacOS/Dayline --snapshot out.png --now 14:56 --size 214x700`.
- Never launch the app normally from a session (calendar permission prompt); use `--snapshot` or `--demo`.
- No SwiftUI macros (`@State`, `@Observable`): they don't compile with the Command Line Tools.
- Pure logic goes in `DayModel` with a check in `Tests/SelfTest.swift`.
- Every architectural decision gets a new ADR appended to the "Architecture decisions" section of README.md (never rewrite old ones; mark them superseded).
- UI text is English.
