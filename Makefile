.PHONY: help setup dev server server-fg test test-e2e test-e2e-ui test-e2e-headed test-e2e-debug test-engine clean deps reset console iex routes lint credo dialyzer format check stop status restart logs logs-clear debate telephone trivia deps-outdated hooks

# Default target
help:
	@echo "Lilbots Development Commands"
	@echo "============================"
	@echo ""
	@echo "Setup:"
	@echo "  make setup        - Install all dependencies (Elixir + Node)"
	@echo "  make deps         - Install Elixir dependencies only"
	@echo ""
	@echo "Development:"
	@echo "  make server       - Start server (background, logs to /tmp/lilbots.log)"
	@echo "  make server-fg    - Start server (foreground)"
	@echo "  make dev          - Start server with iex console"
	@echo "  make stop         - Stop running server"
	@echo "  make restart      - Stop and start server fresh"
	@echo "  make logs         - Tail server logs"
	@echo "  make logs-clear   - Clear server logs"
	@echo "  make status       - Check if server is running"
	@echo "  make console      - Open iex console (no server)"
	@echo "  make routes       - List all routes"
	@echo ""
	@echo "Testing:"
	@echo "  make test         - Run Elixir tests"
	@echo "  make test-engine  - Run meta preset engine tests"
	@echo "  make test-e2e     - Run Playwright e2e tests (starts test server)"
	@echo "  make test-e2e-ui  - Run e2e tests with Playwright UI"
	@echo "  make test-e2e-headed - Run e2e tests in headed browser"
	@echo "  make test-e2e-debug  - Run e2e tests in debug mode"
	@echo ""
	@echo "Meta Presets (Games):"
	@echo "  make debate       - Run CLI debate test"
	@echo "  make telephone    - Run CLI telephone test"
	@echo "  make trivia       - Run CLI trivia game"
	@echo ""
	@echo "Code Quality:"
	@echo "  make format       - Format Elixir code"
	@echo "  make lint         - Check formatting"
	@echo "  make credo        - Run credo strict"
	@echo "  make dialyzer     - Run Dialyzer static analysis"
	@echo "  make check        - Run all checks (format + credo + compile warnings + test)"
	@echo "  make deps-outdated - Check for outdated dependencies"
	@echo "  make hooks        - Install git pre-commit hook (format check)"
	@echo ""
	@echo "Cleanup:"
	@echo "  make clean        - Remove build artifacts"
	@echo "  make reset        - Full reset (clean + setup)"

# Setup
setup: deps hooks
	npm install
	npx playwright install chromium

hooks:
	@cp .githooks/pre-commit .git/hooks/pre-commit 2>/dev/null && chmod +x .git/hooks/pre-commit && echo "Installed pre-commit hook" || echo "No .git directory found"

deps:
	mix deps.get

# Development
dev:
	iex -S mix phx.server

server:
	@echo "\n=== SERVER START $$(date '+%Y-%m-%d %H:%M:%S') ===" >> /tmp/lilbots.log
	@nohup mix phx.server >> /tmp/lilbots.log 2>&1 & sleep 2 && make status

server-fg:
	mix phx.server

stop:
	@lsof -ti:4000 | xargs -r kill 2>/dev/null && echo "Stopped server" || echo "No server running"

status:
	@curl -s -o /dev/null -w "Server: HTTP %{http_code}\n" http://localhost:4000 2>/dev/null || echo "Server not running"

restart:
	@lsof -ti:4000 | xargs -r kill 2>/dev/null || true
	@sleep 1
	@echo "\n=== SERVER RESTART $$(date '+%Y-%m-%d %H:%M:%S') ===" >> /tmp/lilbots.log
	@nohup mix phx.server >> /tmp/lilbots.log 2>&1 & sleep 2 && make status

logs-clear:
	@echo "" > /tmp/lilbots.log
	@echo "Logs cleared"

logs:
	@tail -f /tmp/lilbots.log

console:
	iex -S mix

routes:
	mix phx.routes

# Testing
test:
	mix test

test-e2e:
	npx playwright test

test-e2e-ui:
	npx playwright test --ui

test-e2e-headed:
	npx playwright test --headed

test-e2e-debug:
	npx playwright test --debug

debate:
	@mix debate "AI will benefit humanity"

telephone:
	@mix telephone "The quick brown fox jumps over the lazy dog"

trivia:
	@mix trivia "Science and Technology"

test-engine:
	mix test test/lilbots/meta_presets/engine_test.exs

# Code Quality
format:
	mix format

lint:
	mix format --check-formatted

credo:
	mix credo --strict

dialyzer:
	mix dialyzer

deps-outdated:
	mix hex.outdated

check: lint credo
	mix compile --warnings-as-errors
	mix test

# Cleanup
clean:
	rm -rf _build deps node_modules
	rm -rf test-results playwright-report

reset: clean setup
