# Shinonome Shell

- Keep the existing layout, typography and motion. Follow DESIGN.md for visual changes.
- Keep per-output views in ui/, shared state in services/ and Linux helpers in helpers/.
- Prefer Quickshell services and event subscriptions. Keep compositor commands in the compositor adapters.
- Use XDG paths for user data and keep installed resources read-only. Exclude dotfiles, personal assets and generated palettes.
- Keep user-facing text and project documentation in English. Verify changes in a Hyprland session.
- Write commits in lowercase English as `type(scope): description`.
