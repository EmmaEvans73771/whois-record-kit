# whois-record-kit

Turn a raw whois response into structured `key=value` lines keyed by domain
name, using nothing but bash builtins and coreutils.

## Usage

```bash
source whois_record_kit.sh

RAW='Domain Name: EXAMPLE.ORG
Registrar: Example Registrar
Name Server: NS1.EXAMPLE.ORG
Name Server: NS2.EXAMPLE.ORG
'

PARSED="$(whois_record_kit_parse 'example.org' "$RAW")"

whois_record_kit_get "$PARSED" registrar
# => Example Registrar

whois_record_kit_get_all "$PARSED" name_server
# => NS1.EXAMPLE.ORG
#    NS2.EXAMPLE.ORG
```

The three exported functions are:

- `whois_record_kit_parse <domain> <raw-text>` — emit `key=value` lines.
  The domain is echoed as the `domain` key so concatenated records stay
  attributable.
- `whois_record_kit_get <parsed-text> <key>` — print the first value for a
  key, or exit non-zero if the key is absent.
- `whois_record_kit_get_all <parsed-text> <key>` — print every value for a
  key in order, or exit non-zero if the key is absent.

`whois_record_kit_normalize_key` is also exported; it lowercases a field
name and collapses runs of non-alphanumeric characters into single
underscores, which is why `Registrar WHOIS Server` and
`registrar-whois-server` both become `registrar_whois_server`.

## Why this exists

Every registry writes whois output a little differently, and the same field
can appear several times in one record. Rather than guess at each dialect,
the parser makes one decision: a line is a field if it contains a colon and
has a non-empty value after it. Everything else is preserved verbatim under
the pseudo-key `_raw`. That trade-off means you never silently lose input,
but you do have to filter `_raw` out yourself if you only want keyed data.

## The awkward edge

Repeated keys are not merged. `Name Server` appearing three times produces
three `name_server=...` lines. `whois_record_kit_get` returns the first;
`whois_record_kit_get_all` returns all of them in order. If you expected a
single comma-joined value, you will need to join it yourself.
