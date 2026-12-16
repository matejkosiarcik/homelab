#!/bin/sh
set -euf

# Prefer GNU rm when it is installed with a separate executable name
if command -v grm >'/dev/null' 2>&1; then
    rm() {
        command grm "$@"
    }
fi

# Prefer GNU sed when it is installed with a separate executable name
if command -v gsed >'/dev/null' 2>&1; then
    sed() {
        command gsed "$@"
    }
fi

icons_dir="$(git rev-parse --show-toplevel)/icons"
PATH="${PATH}:$(dirname "${0}")/node_modules/.bin"
tmpdir="$(mktemp -d)"
export tmpdir

mkdir "${tmpdir}/file" "${tmpdir}/other"
unzip -q './13_05_osa_icons_svg.zip' -d "${tmpdir}/13_05_osa_icons_svg"

default_image_size='1x1'
default_convert_options='magick INPUT_FILE OUTPUT_FILE'

# Remove ".bin" suffix from 3rd party SVGs
find "${icons_dir}/other" -type f -exec sh -c 'cp "${1}" "${tmpdir}/other/$(basename "${1}" .bin)"' - {} \;

prepare_output_dir() {
    # ${1} - output directory

    if [ "${only_pattern:-}" = '' ]; then
        rm --recursive --force "${1}"
    fi
    mkdir -p "${1}"
}

# Check if an icon should be generated based on the --only filter
should_generate_icon() {
    # ${@} - input and output filepaths

    if [ -z "${only_pattern:-}" ]; then
        return 0 # No "--only" pattern -> return positive code
    fi

    pattern="$(printf '%s' "${only_pattern}" | tr '-' '|')"
    for filepath in "${@}"; do
        if printf '%s\n' "${filepath}" | grep --quiet --extended-regexp ".*(?:${pattern}).*" >'/dev/null'; then
            return 0 # An input or output file matches -> return positive code
        fi
    done

    # No match -> return negative code
    return 1
}

optimize_image() {
    # ${1} - filepath
    if ! should_generate_icon "${1}"; then
        return 0
    fi

    # Skip optimization in dev mode
    if [ "${HOMELAB_ENV-x}" = 'dev' ]; then
        return 0
    fi

    tmpdir2="$(mktemp -d)"
    tmpfile2="${tmpdir2}/$(basename "${1}")"

    if printf '%s' "$(basename "${1}")" | grep --extended-regexp '\.png$' >'/dev/null' 2>&1; then
        cp "${1}" "${tmpfile2}"
        oxipng --opt max --strip safe --force "${tmpfile2}"
        if [ "$(wc -c <"${tmpdir2}/$(basename "${1}")")" -lt "$(wc -c <"${1}")" ]; then
            mv "${tmpfile2}" "${1}"
        fi
        rm --force "${tmpfile2}"

        # cp "${1}" "${tmpfile2}"
        # zopflipng --iterations=100 --filters=01234mepb --lossy_8bit --lossy_transparent -y "${tmpfile2}" "${tmpfile2}"
        # if [ "$(wc -c <"${tmpdir2}/$(basename "${1}")")" -lt "$(wc -c <"${1}")" ]; then
        #     mv "${tmpfile2}" "${1}"
        # fi
        # rm --force "${tmpfile2}"
    fi

    rm --recursive --force "${tmpdir2}"
}

convert_image_draft() {
    # ${1} - imagemagick command
    # ${2} - input file
    # ${3} - output file

    if ! should_generate_icon "${2}" "${3}"; then
        return 0
    fi

    mkdir -p "$(dirname "${3}")"
    command="$(printf '%s' "${1}" | sed --regexp-extended "s~INPUT_FILE~'$(printf '%s' "${2}" | tr '&' ':')'~g;s~OUTPUT_FILE~'${3}'~g;s~RESOLUTION~'${default_image_size}'~g" | tr ':' '&')"
    eval "${command}"
}

convert_image_draft_2() {
    # ${1} - imagemagick command
    # ${2} - input file 1
    # ${3} - input file 2
    # ${4} - output file

    if ! should_generate_icon "${2}" "${3}" "${4}"; then
        return 0
    fi

    mkdir -p "$(dirname "${4}")"
    command="$(printf '%s' "${1}" | sed --regexp-extended "s~INPUT_FILE1~'$(printf '%s' "${2}" | tr '&' ':')'~g;s~INPUT_FILE2~'$(printf '%s' "${3}" | tr '&' ':')'~g;s~OUTPUT_FILE~'${4}'~g;s~RESOLUTION~'${default_image_size}'~g" | tr ':' '&')"
    eval "${command}"
}

convert_image_draft_3() {
    # ${1} - imagemagick command
    # ${2} - input file 1
    # ${3} - input file 2
    # ${4} - input file 3
    # ${5} - output file

    if ! should_generate_icon "${2}" "${3}" "${4}" "${5}"; then
        return 0
    fi

    mkdir -p "$(dirname "${5}")"
    command="$(printf '%s' "${1}" | sed --regexp-extended "s~INPUT_FILE1~'$(printf '%s' "${2}" | tr '&' ':')'~g;s~INPUT_FILE2~'$(printf '%s' "${3}" | tr '&' ':')'~g;s~INPUT_FILE3~'$(printf '%s' "${4}" | tr '&' ':')'~g;s~OUTPUT_FILE~'${5}'~g;s~RESOLUTION~'${default_image_size}'~g" | tr ':' '&')"
    eval "${command}"
}

convert_image_full() {
    # ${1} - input file
    # ${2} - output file

    if ! should_generate_icon "${1}" "${2}"; then
        return 0
    fi

    mkdir -p "$(dirname "${2}")"
    convert_image_draft "${default_convert_options}" "${1}" "${2}"
    convert_image_draft 'magick INPUT_FILE -background none -bordercolor transparent -gravity center -extent RESOLUTION OUTPUT_FILE' "${2}" "${2}"
    optimize_image "${2}"
}

convert_ico() {
    # ${1} - input files
    # ${2} - output file

    if ! should_generate_icon "${1}" "${2}"; then
        return 0
    fi

    mkdir -p "$(dirname "${2}")"
    rm --force "${2}"
    # shellcheck disable=SC2086
    png2ico "${2}" --colors 16 ${1}
}
