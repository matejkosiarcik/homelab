# Jinja utilities

Shared filters to help with rendering templates with `jinja2-cli`.

The Jinja component provides `custom_filters.py` through its `PYTHONPATH`.
Enable it on each rendering command with `--filter custom_filters`.

## Filters

- `regex_fullmatch(value, pattern)` checks whether the entire string matches
- `regex_partialmatch(value, pattern)` checks whether any part of the string matches
- `regex_replace(value, pattern, replacement)` replaces all matches and supports capture-group backreferences
- `regex_escape(value)` escapes a string for use as literal text in a Python regular expression
