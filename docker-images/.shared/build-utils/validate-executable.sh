#!/bin/sh
# shellcheck disable=SC2251
# Inspect executables for unnecessary baggage
set -euf

# Define portable datetime format
date_supports_milliseconds="$(date '+%3N' 2>&1)"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
    # $1 - log level
    # $2+ - message

    log_level="${1}"
    shift
    log_timestamp="$(date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

if [ "${#}" -lt 1 ] || [ "${#}" -gt 2 ] || { [ "${#}" -eq 2 ] && [ "${2}" != '--pie' ]; }; then
    log ERROR 'Usage: validate-executable.sh EXECUTABLE [--pie]'
    exit 1
fi

if ! executable_mode="$(stat -c '%a' "${1}" 2>&1)"; then
    log ERROR "$(printf 'Could not inspect executable mode %s: %s' "${1}" "${executable_mode}")"
    exit 1
fi
executable_mode_value="$((0${executable_mode}))"
if [ "$((executable_mode_value & 0222))" -ne 0 ] || [ "$((executable_mode_value & 0100))" -eq 0 ] || [ "$((executable_mode_value & 07000))" -ne 0 ]; then
    log ERROR "$(printf 'Executable mode must have the user execute bit and no write or special bits: %s (mode %s)' "${1}" "${executable_mode}")"
    exit 1
fi

if ! executable_info="$(file "${1}" 2>&1)"; then
    log ERROR "$(printf 'Could not inspect executable %s: %s' "${1}" "${executable_info}")"
    exit 1
fi

# Executables should be stripped of debug symbols
if ! printf '%s\n' "${executable_info}" | grep --ignore-case 'stripped' >'/dev/null'; then
    log ERROR "$(printf 'Executable is not stripped: %s' "${executable_info}")"
    exit 1
fi
if printf '%s\n' "${executable_info}" | grep --ignore-case 'not stripped\|with debuginfo' >'/dev/null'; then
    log ERROR "$(printf 'Executable contains debug symbols: %s' "${executable_info}")"
    exit 1
fi

# Executables should be built without BuildID - relevant for Rust and Go programs
if printf '%s\n' "${executable_info}" | grep --ignore-case 'buildid\|build-id' >'/dev/null'; then
    log ERROR "$(printf 'Executable contains a BuildID: %s' "${executable_info}")"
    exit 1
fi

# Executables must be statically linked ELF binaries
if ! printf '%s\n' "${executable_info}" | grep --quiet 'ELF'; then
    log ERROR "Executable is not an ELF binary: ${executable_info}"
    exit 1
fi
if ! elf_header="$(readelf -h "${1}" 2>&1)"; then
    log ERROR "Could not inspect ELF header: ${elf_header}"
    exit 1
fi
if ! printf '%s\n' "${elf_header}" | grep --extended-regexp --quiet 'Type:[[:space:]]+(EXEC|DYN)([[:space:]]|$)' || ! printf '%s\n' "${executable_info}" | grep --quiet --ignore-case 'executable'; then
    log ERROR "Executable is not an ELF executable: ${1}"
    exit 1
fi
if [ "${2:-}" = '--pie' ] && ! printf '%s\n' "${elf_header}" | grep --extended-regexp --quiet 'Type:[[:space:]]+DYN([[:space:]]|$)'; then
    log ERROR "Executable is not position independent: ${1}"
    exit 1
fi
if ! section_headers="$(readelf -SW "${1}" 2>&1)"; then
    log ERROR "Could not inspect ELF sections: ${section_headers}"
    exit 1
fi
if unwanted_sections="$(printf '%s\n' "${section_headers}" | grep --extended-regexp '[[:space:]]\.(note\.go\.buildid|note\.gnu\.build-id|debug([_.][[:alnum:]_.]+)?|zdebug_[[:alnum:]_.]+|gnu_debug(link|altlink)|comment)([[:space:]]|$)')"; then
    log ERROR "$(printf 'Executable contains unwanted ELF sections: %s' "${unwanted_sections}")"
    exit 1
fi
if symbol_sections="$(printf '%s\n' "${section_headers}" | grep --extended-regexp '[[:space:]]\.(symtab|symtab_shndx|strtab)([[:space:]]|$)')"; then
    log ERROR "$(printf 'Executable contains symbol table sections: %s' "${symbol_sections}")"
    exit 1
fi
if ! program_headers="$(readelf -l "${1}" 2>&1)"; then
    log ERROR "Could not inspect program headers: ${program_headers}"
    exit 1
fi
if ! dynamic_section="$(readelf -d "${1}" 2>&1)"; then
    log ERROR "Could not inspect dynamic section: ${dynamic_section}"
    exit 1
fi
if printf '%s\n' "${program_headers}" | grep --quiet 'INTERP'; then
    log ERROR "Executable requires an ELF interpreter: ${1}"
    exit 1
fi
if printf '%s\n' "${dynamic_section}" | grep --extended-regexp --quiet '\((NEEDED|RPATH|RUNPATH|TEXTREL)\)'; then
    log ERROR "Executable requires shared libraries or has dynamic-linker metadata: ${1}"
    exit 1
fi

log INFO "$(printf 'Validated executable: %s' "${executable_info}")"
