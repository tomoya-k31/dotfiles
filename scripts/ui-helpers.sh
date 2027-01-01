#!/usr/bin/env bash

# UI Helper Functions for better visual output
# Usage: source this file in your scripts

# Color definitions
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Check if terminal supports colors
if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ] && _tput_colors=$(tput colors 2>/dev/null) && [ "${_tput_colors:-0}" -ge 8 ] 2>/dev/null; then
  USE_COLORS=true
else
  USE_COLORS=false
fi
unset _tput_colors

# Function to print colored text if terminal supports it
print_color() {
  local color="$1"
  local text="$2"
  if [ "$USE_COLORS" = true ]; then
    echo -e "${color}${text}${NC}"
  else
    echo "$text"
  fi
}

# Phase headers
print_phase() {
  local phase="$1"
  local title="$2"
  print_color "$BOLD$BLUE" "\n🔄 Phase $phase: $title"
  print_color "$GRAY" "$(printf '%.0s─' {1..50})"
}

# Step headers
print_step() {
  local step="$1"
  local title="$2"
  print_color "$BOLD$CYAN" "\n📋 Step $step: $title"
}

# Success messages
print_success() {
  local message="$1"
  print_color "$GREEN" "✅ $message"
}

# Warning messages
print_warning() {
  local message="$1"
  print_color "$YELLOW" "⚠️  $message"
}

# Error messages
print_error() {
  local message="$1"
  print_color "$RED" "❌ $message"
}

# Info messages
print_info() {
  local message="$1"
  print_color "$CYAN" "ℹ️  $message"
}

# Progress messages
print_progress() {
  local message="$1"
  print_color "$PURPLE" "⏳ $message"
}

# File operation messages
print_file_updated() {
  local file="$1"
  print_color "$YELLOW" "📝 Updated: $file"
}

print_file_processed() {
  local file="$1"
  print_color "$CYAN" "⚙️  Processing: $file"
}

# Git operation messages
print_git_fetch() {
  print_color "$BLUE" "🌐 Fetching from remote..."
}

print_git_pull() {
  print_color "$BLUE" "⬇️  Pulling remote updates..."
}

print_git_stash() {
  print_color "$YELLOW" "📦 Stashing local changes..."
}

print_git_unstash() {
  print_color "$YELLOW" "📤 Restoring stashed changes..."
}

# Conflict messages
print_conflict() {
  local file="$1"
  print_color "$RED" "⚔️  Conflict detected: $file"
}

print_no_conflicts() {
  local file="$1"
  print_color "$GREEN" "✅ No conflicts: $file"
}

# Completion messages
print_completion() {
  local operation="$1"
  print_color "$BOLD$GREEN" "\n🎉 $operation completed successfully!"
  print_color "$GRAY" "$(printf '%.0s═' {1..50})"
}

# Section separators
print_separator() {
  print_color "$GRAY" "$(printf '%.0s─' {1..30})"
}

print_header() {
  local title="$1"
  local inner_width=48
  if [ "${#title}" -gt 46 ]; then
    inner_width=$((${#title} + 2))
  fi
  local border pad
  border=$(printf '%*s' "$inner_width" '' | tr ' ' '─')
  pad=$((inner_width - ${#title} - 2))
  print_color "$BOLD$WHITE" "\n╭${border}╮"
  print_color "$BOLD$WHITE" "│ ${title}$(printf '%*s' "$pad" '') │"
  print_color "$BOLD$WHITE" "╰${border}╯"
}
