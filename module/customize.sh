#!/system/bin/sh

INSTALLER="$MODPATH/common/install.sh"
[ -r "$INSTALLER" ] || abort "! Missing installer: common/install.sh"

. "$INSTALLER"
euicc_install
