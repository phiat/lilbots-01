# Agent Instructions

Uses **bd** (beads) for issue tracking.

## Commands
```bash
bd ready                          # Find work
bd update <id> --status in_progress  # Claim
bd close <id>                     # Complete
bd sync                           # Sync with git
```

## Session End Checklist
```bash
mix precommit          # Run tests/format/credo
bd sync                # Sync beads
git add -A && git commit -m "..."
git push               # REQUIRED - work not done until pushed
```
