#!/usr/bin/env bash
# whois-record-kit: turn raw whois text into structured fields.
#
# Design note: whois output is famously inconsistent. Rather than guess at
# every registry's dialect, we expose one small, predictable parser that
# understands the common `Key: Value` shape and folds repeated keys into an
# array. Unrecognised lines are preserved verbatim under the pseudo-key
# `_raw` so callers can still inspect what arrived.
#
# All functions are pure with respect to their arguments: they never read
# environment variables, never touch the network, and never write files.
# That makes the test suite deterministic and keeps the library usable as a
# filter in a pipeline.

set -euo pipefail

# whois_record_kit_parse <domain> <raw-text>
#
# Parse a whois response into `key=value` lines on stdout.
#
# Keys are lowercased and have internal whitespace collapsed to a single
# underscore, so `Registrar WHOIS Server` becomes `registrar_whois_server`.
# When a key repeats (common for `Name Server`, `Status`, `Domain Status`),
# each occurrence is emitted on its own line with the same key; callers that
# want a list can read them in order, and callers that want the first value
# can stop at the first match.
#
# Lines without a colon, or with an empty value, are skipped from the
# keyed output but retained under `_raw` so nothing is silently lost.
#
# The domain argument is echoed as the `domain` key so that a batch of
# records can be concatenated and still be attributed to their source.
whois_record_kit_parse() {
    if [ "$#" -ne 2 ]; then
        printf 'whois_record_kit_parse: expected 2 arguments, got %d\n' "$#" >&2
        return 2
    fi

    local domain="$1"
    local raw="$2"

    printf 'domain=%s\n' "$domain"

    # `while IFS= read -r line` preserves leading/trailing whitespace and
    # backslashes; the `|| [ -n "$line" ]` tail handles input whose final
    # line lacks a newline, which happens with piped whois output.
    local line key value
    while IFS= read -r line || [ -n "$line" ]; do
        if [[ "$line" == *:* ]]; then
            key="${line%%:*}"
            value="${line#*:}"
            # Trim surrounding whitespace from the value.
            value="${value#"${value%%[![:space:]]*}"}"
            value="${value%"${value##*[![:space:]]}"}"
            if [ -n "$value" ]; then
                key="$(whois_record_kit_normalize_key "$key")"
                if [ -n "$key" ]; then
                    printf '%s=%s\n' "$key" "$value"
                    continue
                fi
            fi
        fi
        printf '_raw=%s\n' "$line"
    done <<< "$raw"
}

# whois_record_kit_normalize_key <key>
#
# Lowercase a field name and turn runs of non-alphanumeric characters into
# single underscores. We deliberately drop leading/trailing underscores so
# that `Name Server` and `name-server` map to the same key.
whois_record_kit_normalize_key() {
    local key="$1"
    key="${key,,}"
    # Replace every character that is not a-z or 0-9 with an underscore.
    key="$(printf '%s' "$key" | tr -c 'a-z0-9' '_')"
    # Collapse runs of underscores.
    while [[ "$key" == *__* ]]; do
        key="${key//__/_}"
    done
    # Trim leading/trailing underscores.
    key="${key#_}"
    key="${key%_}"
    printf '%s' "$key"
}

# whois_record_kit_get <parsed-text> <key>
#
# Return the first value for <key> from text produced by
# whois_record_kit_parse. Prints nothing and returns 1 when the key is
# absent, so callers can distinguish "missing" from "empty" (which the
# parser never emits, but a caller might construct by hand).
whois_record_kit_get() {
    if [ "$#" -ne 2 ]; then
        printf 'whois_record_kit_get: expected 2 arguments, got %d\n' "$#" >&2
        return 2
    fi

    local parsed="$1"
    local want="$2"
    local line
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "$want="*)
                printf '%s\n' "${line#*=}"
                return 0
                ;;
        esac
    done <<< "$parsed"
    return 1
}

# whois_record_kit_get_all <parsed-text> <key>
#
# Print every value for <key>, one per line, in the order they appeared.
# Returns 1 if the key was not present at all.
whois_record_kit_get_all() {
    if [ "$#" -ne 2 ]; then
        printf 'whois_record_kit_get_all: expected 2 arguments, got %d\n' "$#" >&2
        return 2
    fi

    local parsed="$1"
    local want="$2"
    local found=1
    local line
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "$want="*)
                printf '%s\n' "${line#*=}"
                found=0
                ;;
        esac
    done <<< "$parsed"
    return "$found"
}

# Allow `source whois_record_kit.sh` in a shell without running anything.
# Bash sources a file in the current shell, so there is no main to dispatch.
