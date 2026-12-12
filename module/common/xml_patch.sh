#!/system/bin/sh

set -u
BB=${BUSYBOX:-/data/adb/ksu/bin/busybox}

fail() {
    echo "xml_patch: $*" >&2
    exit 1
}

[ "$#" -eq 2 ] || fail "usage: xml_patch.sh INPUT OUTPUT"
INPUT=$1
OUTPUT=$2

[ -r "$INPUT" ] && [ -f "$INPUT" ] || fail "input is not readable"
[ "$INPUT" != "$OUTPUT" ] || fail "input and output must differ"
[ ! -e "$OUTPUT" ] && [ ! -L "$OUTPUT" ] || fail "output already exists"

$BB awk '
BEGIN {
    a = "oplus.software.radio.esim_support"
    b = "oplus.software.radio.esim_support_sn220u"
}
/^[ \t]*<oplus-config>[ \t]*$/ { roots++ }
/^[ \t]*<\/oplus-config>[ \t]*$/ { closes++ }
index($0, "name=\"" a "\"") { have_a++ }
index($0, "name=\"" b "\"") { have_b++ }
END {
    if (roots != 1 || closes != 1 || have_a > 1 || have_b > 1) exit 1
}
' "$INPUT" || fail "unsupported Oplus feature XML"

$BB awk '
BEGIN {
    a = "oplus.software.radio.esim_support"
    b = "oplus.software.radio.esim_support_sn220u"
}
index($0, "name=\"" a "\"") { have_a = 1 }
index($0, "name=\"" b "\"") { have_b = 1 }
/^[ \t]*<\/oplus-config>[ \t]*$/ {
    if (!have_a) print "\t<oplus-feature name=\"oplus.software.radio.esim_support\"/>"
    if (!have_b) print "\t<oplus-feature name=\"oplus.software.radio.esim_support_sn220u\"/>"
}
{ print }
' "$INPUT" > "$OUTPUT" || {
    $BB rm -f "$OUTPUT"
    fail "cannot generate output"
}

[ "$($BB grep -c 'name="oplus.software.radio.esim_support"/>' "$OUTPUT")" -eq 1 ] || fail "missing eSIM feature"
[ "$($BB grep -c 'name="oplus.software.radio.esim_support_sn220u"/>' "$OUTPUT")" -eq 1 ] || fail "missing SN220U feature"
