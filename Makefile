.PHONY: help setup dev server server-log test test-e2e test-e2e-ui test-e2e-headed test-e2e-debug test-engine clean deps reset db-reset db-migrate console iex routes lint format check stop status restart restart-log logs debate telephone trivia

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
	@echo "  make dev          - Start server with iex console"
	@echo "  make server       - Start server (foreground)"
	@echo "  make server-log   - Start server with logging to /tmp/lilbots.log"
	@echo "  make stop         - Stop running server on port 4000"
	@echo "  make restart      - Stop and start server fresh"
	@echo "  make restart-log  - Restart with fresh logs"
	@echo "  make logs         - Tail server logs"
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
	@echo "  make check        - Run all checks (format + compile warnings + test)"
	@echo ""
	@echo "Database:"
	@echo "  make db-reset     - Drop, create, and migrate database"
	@echo "  make db-migrate   - Run migrations"
	@echo ""
	@echo "Cleanup:"
	@echo "  make clean        - Remove build artifacts"
	@echo "  make reset        - Full reset (clean + setup)"

# Setup
setup: deps
	npm install
	npx playwright install chromium
	mix ecto.setup 2>/dev/null || true

deps:
	mix deps.get

# Development
dev:
	iex -S mix phx.server

server:
	mix phx.server

stop:
	@lsof -ti:4000 | xargs -r kill 2>/dev/null && echo "Stopped server on port 4000" || echo "No server running on port 4000"

status:
	@sleep 1 && curl -s -o /dev/null -w "Server status: HTTP %{http_code}\n" http://localhost:4000 || echo "Server not running"

restart:
	@lsof -ti:4000 | xargs -r kill 2>/dev/null || true
	@sleep 1
	@mix phx.server & sleep 3 && curl -s -o /dev/null -w "Server restarted: HTTP %{http_code}\n" http://localhost:4000

server-log:
	@echo "" > /tmp/lilbots.log
	@nohup mix phx.server >> /tmp/lilbots.log 2>&1 & sleep 2 && make status

restart-log:
	@lsof -ti:4000 | xargs -r kill 2>/dev/null || true
	@sleep 1
	@echo "" > /tmp/lilbots.log
	@nohup mix phx.server >> /tmp/lilbots.log 2>&1 & sleep 2 && make status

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

check: lint
	mix compile --warnings-as-errors
	mix test

# Database
db-reset:
	mix ecto.reset

db-migrate:
	mix ecto.migrate

# Cleanup
clean:
	rm -rf _build deps node_modules
	rm -rf test-results playwright-report

reset: clean setup
