import re


def regex_fullmatch(value: str, pattern: str) -> bool:
    return re.fullmatch(pattern, value) is not None


def regex_partialmatch(value: str, pattern: str) -> bool:
    return re.search(pattern, value) is not None


def regex_replace(value: str, pattern: str, replacement: str) -> str:
    return re.sub(pattern, replacement, value)


def regex_escape(value: str) -> str:
    return re.escape(value)
