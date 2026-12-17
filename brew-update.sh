#!/usr/bin/env bash
set -e

# Update homebrew
brew update

# Update packages
brew upgrade

# Clean up
brew cleanup
