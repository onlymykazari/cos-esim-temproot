#!/system/bin/sh
# Status report for ColorOS eUICC. Read-only, except that it starts the LPA
# on demand to test what its own process can see.
# Run it from the KernelSU manager ("Action") or:
#   su -c 'sh /data/adb/modules/coloros_euicc_restore/action.sh'

LPA=com.google.android.euicc
LPA_SERVICE=com.android.euicc.service.EuiccServiceImpl
HAL_IFACE=vendor.oplus.hardware.esim.IOplusEsim/default
APK=/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk
HAL_BIN=/odm/bin/hw/vendor.oplus.hardware.esim@1.0-service
FEATURE_XML=/my_product/etc/extension/com.oplus.oplus-feature.xml

ok=0
bad=0
pass() { echo "  [ OK ] $*"; ok=$((ok + 1)); }
fail() { echo "  [FAIL] $*"; bad=$((bad + 1)); }
note() { echo "  [ .. ] $*"; }

echo "== ColorOS eUICC status =="

echo "-- Module files --"
if [ -r "$APK" ]; then pass "Google LPA: $APK"; else fail "missing $APK (module disabled or not mounted yet)"; fi
if [ -x "$HAL_BIN" ]; then pass "Oplus eSIM HAL: $HAL_BIN"; else fail "missing $HAL_BIN"; fi
if grep -q 'name="oplus.software.radio.esim_support"' "$FEATURE_XML" 2>/dev/null; then
    pass "oplus feature: radio.esim_support"
else
    fail "radio.esim_support missing from $FEATURE_XML"
fi

echo "-- Android side --"
if pm path "$LPA" >/dev/null 2>&1; then pass "package $LPA"; else fail "package $LPA is not registered"; fi
if pm has-feature android.hardware.telephony.euicc >/dev/null 2>&1; then
    pass "feature android.hardware.telephony.euicc"
else
    fail "feature android.hardware.telephony.euicc is missing"
fi

echo "-- Properties (the Settings entry needs both) --"
value=$(getprop ro.vendor.oplus.radio.esim.feature)
if [ "$value" = "2" ]; then
    pass "ro.vendor.oplus.radio.esim.feature=2"
else
    fail "ro.vendor.oplus.radio.esim.feature=[$value], expected 2"
fi
value=$(getprop ro.vendor.oplus.esim.support)
if [ -n "$value" ] && [ "$value" != "0" ]; then
    pass "ro.vendor.oplus.esim.support=$value (Settings entry gate)"
else
    fail "ro.vendor.oplus.esim.support is unset: the eSIM entry stays hidden"
    echo "         It comes from this module's system.prop. Under temporary"
    echo "         root the HAL never publishes it, so soft reboot to apply."
fi

echo "-- LPA mount visibility --"
pid=$(pidof "$LPA" | cut -d' ' -f1)
if [ -z "$pid" ]; then
    note "LPA is idle, starting it for the check"
    am start-service -n "$LPA/$LPA_SERVICE" >/dev/null 2>&1
    waited=0
    while [ "$waited" -lt 20 ]; do
        pid=$(pidof "$LPA" | cut -d' ' -f1)
        [ -n "$pid" ] && break
        waited=$((waited + 1))
        sleep 0.25
    done
    sleep 1
fi
if [ -n "$pid" ] && [ -d "/proc/$pid" ] && [ -r "/proc/$pid/root$APK" ]; then
    pass "LPA process can see its own APK (module unmount is not hiding it)"
else
    fail "LPA cannot see its own APK, so it crash-loops and eSIM pages fail"
    echo "         Fix, once per device: KernelSU manager > App profile >"
    echo "         com.google.android.euicc > turn OFF 'Unmount modules'."
    echo "         修复（每台设备一次）：KernelSU 管理器 > 应用配置 >"
    echo "         com.google.android.euicc > 关闭「卸载模块文件」。"
fi

echo "-- eSIM HAL (optional for a removable eUICC) --"
if service check "$HAL_IFACE" 2>/dev/null | grep -q ': found'; then
    pass "HAL registered: $HAL_IFACE"
else
    note "HAL not registered. Expected under temporary root; not needed for a removable eUICC"
fi

echo "-- Summary: $ok passed, $bad failed --"
[ "$bad" -eq 0 ]
