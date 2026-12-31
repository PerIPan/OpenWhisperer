# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Open Whisperer is a macOS **menubar app** (Swift/SwiftUI, Apple Silicon, macOS 14+) that adds full voice mode to **Claude Code**, **Codex CLI**, and **Pi**: dictation in (speech→text, typed into the focused app) and spoken replies out (text→speech). Everything runs locally — no cloud APIs.

> **README scope.** `README.md` is the user-facing document: what the app does, how to install it, the configuration reference, and the notes of the two newest releases. `CHANGELOG.md` has every note that stood in the README, from 1.5.0 on, those two included; the notes of 1.10.0, 1.10.1 and 1.11.0 and of the releases before 1.5.0 are on GitHub's releases page only. The README was rewritten for the Swift architecture and is accurate — the only Python mentions left, in both files, are historical prose saying the Python server, virtualenv and `setup.sh` are *gone*. (An earlier version of this note warned the README still documented that stack; it no longer does.) The old `[VOICE:]` tag is mentioned only to say it is gone (the 1.5.0 note in `CHANGELOG.md`, and "no … `[VOICE:]` tag is required" in the README); leave those lines. What actually runs is in "Voice-turn handshake" in AGENTS.md.

For commands, testing, changes workflow, commit message rules, architecture details, and developer conventions:
See @AGENTS.md
