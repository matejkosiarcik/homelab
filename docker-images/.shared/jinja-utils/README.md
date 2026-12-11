# Jinja utilities

Shared filters to help with rendering templates with `jinja2-cli`.

Copy `custom_filters.py` to `/output/python-vendor/custom_filters.py` in the `jinja` stage, where the existing `PYTHONPATH` makes it importable.
Enable it on each rendering command with `--filter custom_filters`.

## Filters

- `regex_fullmatch(value, pattern)` checks whether the entire string matches
- `regex_partialmatch(value, pattern)` checks whether any part of the string matches
- `regex_replace(value, pattern, replacement)` replaces all matches and supports capture-group backreferences
- `regex_escape(value)` escapes a string for use as literal text in a Python regular expression
