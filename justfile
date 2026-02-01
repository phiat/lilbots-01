# Lilbots Development Commands
# Run `just --list` to see all available recipes

set dotenv-load
set quiet

log := "/tmp/lilbots.log"

# Setup -----------------------------------------------------------------------

# Install all dependencies (Elixir + Node + hooks)
setup: deps hooks
    npm install
    npx playwright install chromium

# Install git pre-commit hook
hooks:
    cp .githooks/pre-commit .git/hooks/pre-commit 2>/dev/null && chmod +x .git/hooks/pre-commit && echo "Installed pre-commit hook" || echo "No .git directory found"

# Install Elixir dependencies
deps:
    mix deps.get

# Development ------------------------------------------------------------------

# Start server with iex console
dev:
    iex -S mix phx.server

# Start server (background, logs to /tmp/lilbots.log)
server:
    echo "\n=== SERVER START $(date '+%Y-%m-%d %H:%M:%S') ===" >> {{ log }}
    nohup mix phx.server >> {{ log }} 2>&1 & sleep 2 && just status

# Start server (foreground)
server-fg:
    mix phx.server

# Stop running server
stop:
    lsof -ti:4000 | xargs -r kill 2>/dev/null && echo "Stopped server" || echo "No server running"

# Check if server is running
status:
    curl -s -o /dev/null -w "Server: HTTP %{http_code}\n" http://localhost:4000 2>/dev/null || echo "Server not running"

# Stop and start server fresh
restart:
    lsof -ti:4000 | xargs -r kill 2>/dev/null || true
    sleep 1
    echo "\n=== SERVER RESTART $(date '+%Y-%m-%d %H:%M:%S') ===" >> {{ log }}
    nohup mix phx.server >> {{ log }} 2>&1 & sleep 2 && just status

# Tail server logs
logs:
    tail -f {{ log }}

# Clear server logs
logs-clear:
    echo "" > {{ log }}
    echo "Logs cleared"

# Open iex console (no server)
console:
    iex -S mix

# List all routes
routes:
    mix phx.routes

# Testing ----------------------------------------------------------------------

# Run Elixir tests (optionally pass a file: just test test/lilbots/agent_test.exs)
test *args:
    mix test {{ args }}

# Run meta preset engine tests
test-engine:
    mix test test/lilbots/meta_presets/engine_test.exs

# Run Playwright e2e tests
test-e2e:
    npx playwright test

# Run e2e tests with Playwright UI
test-e2e-ui:
    npx playwright test --ui

# Run e2e tests in headed browser
test-e2e-headed:
    npx playwright test --headed

# Run e2e tests in debug mode
test-e2e-debug:
    npx playwright test --debug

# Meta Presets (Games) ---------------------------------------------------------

# Run CLI debate (default: "AI will benefit humanity")
debate topic="AI will benefit humanity":
    mix debate "{{ topic }}"

# Run CLI telephone game (default: "The quick brown fox jumps over the lazy dog")
telephone message="The quick brown fox jumps over the lazy dog":
    mix telephone "{{ message }}"

# Run CLI trivia game (default: "Science and Technology")
trivia category="Science and Technology":
    mix trivia "{{ category }}"

# Code Quality -----------------------------------------------------------------

# Format Elixir code
format:
    mix format

# Check formatting
lint:
    mix format --check-formatted

# Run credo strict
credo:
    mix credo --strict

# Run Dialyzer static analysis
dialyzer:
    mix dialyzer

# Check for outdated dependencies
deps-outdated:
    mix hex.outdated

# Run all checks (format + credo + compile warnings + test)
check: lint credo
    mix compile --warnings-as-errors
    mix test

# Cleanup ----------------------------------------------------------------------

# Remove build artifacts
clean:
    rm -rf _build deps node_modules
    rm -rf test-results playwright-report

# Full reset (clean + setup)
reset: clean setup
