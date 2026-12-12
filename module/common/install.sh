#!/system/bin/sh

BB=/data/adb/ksu/bin/busybox
XML_TMP=

install_fail() {
    abort "! $*"
}

cleanup_install() {
    [ -n "$XML_TMP" ] && [ -e "$XML_TMP" ] && $BB rm -f "$XML_TMP"
}

apply_context() {
    /system/bin/chcon "$1" "$2" >/dev/null 2>&1 || install_fail "Cannot label $2"
}

generate_feature_mirror() {
    FEATURE_SOURCE=
    for candidate in \
        /my_product/etc/extension/com.oplus.oplus-feature.xml \
        /system/my_product/etc/extension/com.oplus.oplus-feature.xml
    do
        if [ -r "$candidate" ] && [ -f "$candidate" ]; then
            FEATURE_SOURCE=$candidate
            break
        fi
    done
    [ -n "$FEATURE_SOURCE" ] || install_fail "Cannot find com.oplus.oplus-feature.xml"

    destination_dir=$MODPATH/system/my_product/etc/extension
    destination=$destination_dir/com.oplus.oplus-feature.xml
    $BB mkdir -p "$destination_dir" || install_fail "Cannot create feature destination"

    XML_TMP=$destination_dir/.euicc-feature.$$
    trap 'cleanup_install' EXIT HUP INT TERM
    $BB ash "$MODPATH/common/xml_patch.sh" "$FEATURE_SOURCE" "$XML_TMP" || install_fail "Cannot patch Oplus feature XML"
    $BB mv -f "$XML_TMP" "$destination" || install_fail "Cannot install Oplus feature XML"
    XML_TMP=
    set_perm "$destination" 0 0 0644
    apply_context u:object_r:system_file:s0 "$destination"
}

set_module_metadata() {
    set_perm "$MODPATH/customize.sh" 0 0 0755
    set_perm "$MODPATH/common/install.sh" 0 0 0755
    set_perm "$MODPATH/common/xml_patch.sh" 0 0 0755
    set_perm "$MODPATH/action.sh" 0 0 0755
    set_perm "$MODPATH/module.prop" 0 0 0644
    set_perm "$MODPATH/system.prop" 0 0 0644
    set_perm_recursive "$MODPATH/initrc" 0 0 0755 0644
    set_perm_recursive "$MODPATH/system" 0 0 0755 0644
    set_perm "$MODPATH/system/odm/bin/hw/vendor.oplus.hardware.esim@1.0-service" 0 2000 0755
}

apply_static_contexts() {
    apply_context u:object_r:system_file:s0 "$MODPATH/system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk"
    apply_context u:object_r:system_file:s0 "$MODPATH/system/system_ext/etc/permissions/privapp_whitelist_com.google.android.euicc.xml"
    apply_context u:object_r:system_file:s0 "$MODPATH/system/system_ext/etc/default-permissions/default-permissions-euicc.xml"
    apply_context u:object_r:system_file:s0 "$MODPATH/system/system_ext/etc/permissions/euicc-restoration.xml"
    apply_context u:object_r:vendor_configs_file:s0 "$MODPATH/initrc/esim@1.0-service.rc"
    apply_context u:object_r:vendor_configs_file:s0 "$MODPATH/system/odm/etc/permissions/android.hardware.telephony.euicc.xml"
    apply_context u:object_r:vendor_configs_file:s0 "$MODPATH/system/odm/etc/vintf/manifest/manifest_oplus_esim.xml"
    apply_context u:object_r:vendor_file:s0 "$MODPATH/system/odm/lib64/vendor.oplus.hardware.esim-V1-ndk.so"
    apply_context u:object_r:hal_esim_default_exec:s0 "$MODPATH/system/odm/bin/hw/vendor.oplus.hardware.esim@1.0-service"
}

euicc_install() {
    ui_print "- Installing ColorOS eUICC (cos-esim, temporary-root build)"
    set_module_metadata
    generate_feature_mirror
    apply_static_contexts
    trap - EXIT HUP INT TERM
    cleanup_install
    ui_print "- Installation complete"
    ui_print "- Normal root: reboot to apply."
    ui_print "- TEMPORARY ROOT: do NOT reboot the device, you would lose root."
    ui_print "  Apply with a soft reboot instead."
    ui_print "- Then, once per device: KernelSU manager > App profile >"
    ui_print "  com.google.android.euicc > turn OFF 'Unmount modules'."
    ui_print "  Without it the LPA crash-loops and every eSIM page fails."
    ui_print "- Run this module's Action to check the status."
}
