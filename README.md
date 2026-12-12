# cos-esim for temporary root (ColorOS eUICC)

**[中文说明](README.zh-CN.md)**

A KernelSU module that restores the **native eSIM management entry** and the
**Google LPA** on a **OnePlus 13T (China, PKX110) running ColorOS 16**, for
**removable eUICC cards** (eSTK.me / 5ber / 9eSIM) in the physical SIM2 slot.

This is **Danel's cos-esim** with the changes needed for **temporary root**,
where KernelSU is loaded after the kernel has booted and a real reboot drops
root. It is the ColorOS sibling of
[oxygenos-euicc-restore](https://github.com/onlymykazari/oxygenos-euicc-restore).

> ## ⚠️ Built for temporary root
>
> - **Never reboot the device to apply it.** You would lose root. Use a
>   **soft reboot**.
> - Stock cos-esim does nothing under temporary root: its installer tells you
>   to reboot, and two things it relies on never happen without one.
> - One step is manual and cannot be automated: exempt
>   `com.google.android.euicc` from module unmounting, **once per device**.

## Why stock cos-esim does not work under temporary root

1. **The Google LPA crash-loops.** KernelSU's kernel umount strips the module
   mounts from every ordinary app process, so `com.google.android.euicc`
   cannot open its own APK and dies on every start. Every eSIM page then
   fails. This is not specific to temporary root: it happens with any root
   setup that unmounts modules for apps.
2. **The Settings entry stays hidden.** `ro.vendor.oplus.esim.support` gates
   the entry (`EuiccDemand.getEsimDisplayType`). Normally the Oplus eSIM HAL
   publishes it at boot from `ro.vendor.oplus.radio.esim.feature`. Under
   temporary root the HAL never runs, so nobody sets it.
3. **The HAL is never loaded.** `initrc/esim@1.0-service.rc` is only imported
   by init at a real boot. Even when started by hand the HAL cannot register,
   because `servicemanager` has been running since the real boot and cached
   the VINTF manifest before the module was mounted. This one does not matter:
   the HAL drives the internal eUICC's power and GPIO mux, which a removable
   eUICC in SIM2 does not use.

## What this build changes

| File | Change |
| --- | --- |
| `system.prop` | Adds `ro.vendor.oplus.esim.support=2`, the Settings entry gate. It is the value the HAL would derive from the existing `ro.vendor.oplus.radio.esim.feature=2`. |
| `common/install.sh` | No longer says "reboot required". Prints the soft-reboot and exemption steps instead. |
| `action.sh` | New. Status check, wired to the module's **Action** button. |
| `scripts/build.py` | New. Verifies the tree and builds the zip. Replaces `validate.sh`, which asserted a stale module id and needed the author's local fixtures. |

The HAL binaries, `EuiccGoogle.apk`, the permission XMLs and the VINTF manifest
are **byte-identical to upstream cos-esim v1.1.0**. The Oplus feature XML
mirror is still generated from the live file at install time.

## Install

**Temporary root**

1. Flash `cos-esim-v1.2.0.zip` from [Releases](../../releases) through the
   KernelSU manager, or run `su -c 'ksud module install <zip>'`.
2. **Soft reboot.** Do not reboot the device.
3. KernelSU manager → **App profile** → `com.google.android.euicc` → turn
   **off** *Unmount modules*. System apps may be hidden in that list until you
   enable *show system apps*. Do this **once per device**: it is stored in the
   KernelSU allowlist on `/data`.
4. KernelSU manager → module → **Action**, or
   `su -c 'ksud module action coloros_euicc_restore'`. Expect `8 passed, 0 failed`.

**Normal root** (KernelSU present at boot): reboot as usual. Step 3 is still
required, because the kernel umount is not specific to temporary root.

**After every real reboot under temporary root:** re-root as you normally do,
then soft reboot. Nothing else should be needed, since step 3 lives on `/data`.
That full cycle has not been exercised yet, see *Not tested*.

## Verified

**Tested on 2026-12-12** by the device owner. OnePlus 13T (PKX110), ColorOS 16
`PKX110_16.0.10.500(CN01)`, Android 16, locked bootloader, KernelSU loaded
after boot (ksud 3.3.1, uapi 6, `kernel_umount` on), metamodule Hybrid Mount
6.2.6, removable eUICC in SIM2.

- The eSIM entry appears in Settings.
- Profile **enable** and **disable** work from the stock UI.
- The status check reports `8 passed, 0 failed`.

Those tests ran on upstream v1.1.0 plus the two fixes this build bakes in:
the unmount exemption and `ro.vendor.oplus.esim.support=2`. v1.2.0 was
installed afterwards with the same result files. It has not been through a
soft reboot on that device yet.

**Not tested**

- Deleting a profile.
- Adding or downloading a profile: the test card was full.
- v1.2.0 after a soft reboot, and a full real-reboot → re-root → soft-reboot
  cycle. The module files, the exemption and the entry-gate property are all
  persistent, so it should come back on its own, but that has not been
  exercised yet.

## What stays inert under temporary root

The Oplus eSIM HAL (`vendor.oplus.hardware.esim.IOplusEsim/default`) does not
run: no `getEsimGpio()` spoof through the service, no `setEsimGpio`,
`setUimPower` or `setHotswap`. Those only drive the internal eUICC. For a
removable eUICC, profile management goes through the AOSP
`EuiccConnector` → LPA path, which is what works here.

## ⚠️ Leave the eSIM master switch alone

Carried over from the OxygenOS port, where it was tested: the Settings master
switch routes SIM2 to the **internal** eUICC, which is dead on China hardware.
It flips the GPIO mux and powers down your working SIM2. It has not been
tested on this build. Do not touch it.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Every eSIM page fails. Logcat shows `Unable to open '/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk'`. | The LPA is still unmounted for `com.google.android.euicc`. | Install step 3. |
| No eSIM entry in Settings. `getprop ro.vendor.oplus.esim.support` is empty. | `system.prop` not applied yet. | Make sure the module is enabled, then soft reboot. |
| The installer stops at `Cannot patch Oplus feature XML`. | The ROM's `com.oplus.oplus-feature.xml` changed shape. | Report it with your build number. |

Useful commands:

```sh
su -c 'ksud module action coloros_euicc_restore'
getprop ro.vendor.oplus.esim.support          # 2
pm has-feature android.hardware.telephony.euicc
```

## Repository layout

```
module/            installable KernelSU module tree, flashed as the zip root
scripts/build.py   verifies the tree and builds dist/cos-esim-v<version>.zip
```

## Credits

- **Danel**: cos-esim, the original ColorOS module. Its binaries and patch
  set are reused unchanged.
- **kinginu**: [oneplus13t-esim](https://github.com/kinginu/oneplus13t-esim),
  the SN220U hardware analysis and removable-eUICC documentation.
- Temporary-root adaptation by **onlymykazari**.

## Disclaimer

The module ships Google's `EuiccGoogle.apk` and a patched copy of OPLUS's
proprietary HAL binary. For personal use on your own device. No warranty. If
your SIM2 dies, disable the module and soft reboot.
