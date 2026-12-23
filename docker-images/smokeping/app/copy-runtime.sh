#!/bin/sh
set -euf

mkdir -p '/output/usr/lib' '/output/usr/share'
cp -a '/usr/lib/perl5' '/output/usr/lib/'
cp -a '/usr/share/perl5' '/output/usr/share/'
find '/output/usr/share/perl5' -type f -name '*.pod' -delete

{
    printf '%s\n' "${@}"
    find '/usr/lib/perl5' -type f -name '*.so'
} >'/workdir/runtime-roots.txt'
while IFS= read -r executable; do
    lddtree -l "${executable}" >>'/workdir/runtime-libraries.txt'
done <'/workdir/runtime-roots.txt'
sort -u '/workdir/runtime-libraries.txt' >'/workdir/runtime-libraries-sorted.txt'
while IFS= read -r library; do
    if [ ! -f "${library}" ]; then
        printf 'Runtime library does not exist: %s\n' "${library}" >&2
        exit 1
    fi
    cp -a --parents "${library}" '/output/'
    resolved_library="$(readlink -f "${library}")"
    if [ "${resolved_library}" != "${library}" ]; then
        cp -a --parents "${resolved_library}" '/output/'
    fi
done <'/workdir/runtime-libraries-sorted.txt'
