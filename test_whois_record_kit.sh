#!/usr/bin/env bash
# Tests for whois-record-kit. Run with: bash test_whois_record_kit.sh

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=whois_record_kit.sh
source "$HERE/whois_record_kit.sh"

PASS=0
FAIL=0

assert_eq() {
    local expected="$1"
    local actual="$2"
    local label="$3"
    if [ "$expected" = "$actual" ]; then
        printf 'ok - %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf 'not ok - %s\n' "$label"
        printf '  expected: %q\n' "$expected"
        printf '  actual:   %q\n' "$actual"
        FAIL=$((FAIL + 1))
    fi
}

assert_ok() {
    local label="$1"
    shift
    if "$@"; then
        printf 'ok - %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf 'not ok - %s\n' "$label"
        FAIL=$((FAIL + 1))
    fi
}

assert_fail() {
    local label="$1"
    shift
    if "$@"; then
        printf 'not ok - %s (expected non-zero exit)\n' "$label"
        FAIL=$((FAIL + 1))
    else
        printf 'ok - %s\n' "$label"
        PASS=$((PASS + 1))
    fi
}

# --- normalize_key -------------------------------------------------------

assert_eq "registrar" "$(whois_record_kit_normalize_key 'Registrar')" "normalize: simple lowercase"
assert_eq "registrar_whois_server" "$(whois_record_kit_normalize_key 'Registrar WHOIS Server')" "normalize: spaces to underscores"
assert_eq "name_server" "$(whois_record_kit_normalize_key 'Name-Server')" "normalize: hyphens to underscores"
assert_eq "domain_status" "$(whois_record_kit_normalize_key '  Domain   Status  ')" "normalize: trims and collapses runs"
assert_eq "" "$(whois_record_kit_normalize_key '   ')" "normalize: whitespace-only becomes empty"

# --- parse: happy path ---------------------------------------------------

RAW=$'Domain Name: EXAMPLE.ORG\nRegistrar: Example Registrar\nRegistrar WHOIS Server: whois.example-registrar.test\n'
PARSED="$(whois_record_kit_parse 'example.org' "$RAW")"

assert_eq "example.org" "$(whois_record_kit_get "$PARSED" domain)" "parse: domain echoed"
assert_eq "EXAMPLE.ORG" "$(whois_record_kit_get "$PARSED" domain_name)" "parse: domain_name captured"
assert_eq "Example Registrar" "$(whois_record_kit_get "$PARSED" registrar)" "parse: registrar captured"
assert_eq "whois.example-registrar.test" "$(whois_record_kit_get "$PARSED" registrar_whois_server)" "parse: multi-word key"

# --- parse: repeated keys ------------------------------------------------

RAW=$'Domain Name: example.org\nName Server: NS1.EXAMPLE.ORG\nName Server: NS2.EXAMPLE.ORG\nName Server: NS3.EXAMPLE.ORG\n'
PARSED="$(whois_record_kit_parse 'example.org' "$RAW")"

assert_eq $'NS1.EXAMPLE.ORG\nNS2.EXAMPLE.ORG\nNS3.EXAMPLE.ORG' "$(whois_record_kit_get_all "$PARSED" name_server)" "parse: repeated keys preserved in order"
assert_eq "NS1.EXAMPLE.ORG" "$(whois_record_kit_get "$PARSED" name_server)" "get: returns first of repeated key"

# --- parse: unkeyed lines go to _raw -------------------------------------

RAW=$'Domain Name: example.org\nThis line has no colon at all\nAnother: value\n'
PARSED="$(whois_record_kit_parse 'example.org' "$RAW")"

assert_eq "This line has no colon at all" "$(whois_record_kit_get "$PARSED" _raw)" "parse: colonless line preserved as _raw"
assert_eq "value" "$(whois_record_kit_get "$PARSED" another)" "parse: keyed line still parsed"

# --- parse: empty values are skipped into _raw ---------------------------

RAW=$'Domain Name:\nRegistrar: Example\n'
PARSED="$(whois_record_kit_parse 'example.org' "$RAW")"

assert_fail "get: empty-valued key is absent" whois_record_kit_get "$PARSED" domain_name
assert_eq "Domain Name:" "$(whois_record_kit_get "$PARSED" _raw)" "parse: empty value kept as _raw"

# --- parse: no trailing newline ------------------------------------------

RAW=$'Domain Name: example.org\nRegistrar: Example'
PARSED="$(whois_record_kit_parse 'example.org' "$RAW")"

assert_eq "Example" "$(whois_record_kit_get "$PARSED" registrar)" "parse: final line without newline"

# --- get: missing key ----------------------------------------------------

PARSED="$(whois_record_kit_parse 'example.org' $'Domain Name: example.org\n')"

assert_fail "get: missing key returns non-zero" whois_record_kit_get "$PARSED" registrar
assert_eq "" "$(whois_record_kit_get "$PARSED" registrar || true)" "get: missing key prints nothing"

# --- get_all: missing key ------------------------------------------------

assert_fail "get_all: missing key returns non-zero" whois_record_kit_get_all "$PARSED" name_server

# --- argument validation -------------------------------------------------

assert_fail "parse: rejects wrong arity" whois_record_kit_parse 'only-one-arg'
assert_fail "get: rejects wrong arity" whois_record_kit_get 'only-one-arg'
assert_fail "get_all: rejects wrong arity" whois_record_kit_get_all 'only-one-arg'

# --- summary -------------------------------------------------------------

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi

# Silence unused-variable warnings from shellcheck for the helper we defined
# but did not end up needing in every run.
: "${assert_ok:-}"
