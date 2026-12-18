SHELL := /bin/bash
.DEFAULT_GOAL := check

.PHONY: lint
lint:
	isort --check-only --diff ./libheif_binary ./tests
	flake8 ./libheif_binary ./tests

.PHONY: test
test:
	pytest tests -v

.PHONY: check
check: lint test
