# ASUS TUF F17 FX707VV: Linux suspend & hibernate fixes

Fixes for two Linux power-management issues on the ASUS TUF Gaming F17 FX707VV:

1. **Not waking from suspend (`s2idle`)** — lid/power/keyboard wake via an ACPI SSDT override.
2. **Screen brightness dropping after hibernate (`S4`)** — systemd save/restore services for `nvidia_wmi_ec_backlight`.

**Tested on:** ASUS TUF Gaming F17 FX707VV, BIOS 332, Arch Linux ([Omarchy](https://omarchy.org/)), Limine bootloader.

## 1. Wake from suspend (s2idle)

**Symptom:** after suspend (s2idle) the laptop never wakes up. The power button, the lid and the keyboard do nothing, and only a hard power-off brings it back.

## Cause

The embedded controller reports the power button, lid and keyboard events through GPE `0x02` (`_GPE._L02`). No device in the DSDT declares GPE `0x02` in a `_PRW` (wake) method, so Linux disarms it while in s2idle and nothing can wake the machine.

S3 (`deep`) sleep doesn't work at all on this model: it won't even resume on an RTC alarm. That leaves s2idle as the only usable mode.

## Fix

A small SSDT ([`lid-prw.asl`](lid-prw.asl)) adds `_PRW {0x02, 0}` to the lid device `\_SB.PC00.LPCB.LID0`. The kernel loads it at boot through the mkinitcpio `acpi_override` hook. The table has to be present at boot: a dummy device with the same `_PRW` loaded at runtime does **not** work.

```bash
git clone https://github.com/fedorrodicev-lgtm/asus-tuf-fx707vv-suspend-fix
cd asus-tuf-fx707vv-suspend-fix
sudo ./lid-fix.sh install    # copies the table, adds the hook, rebuilds the initramfs
# reboot
./lid-fix.sh status          # LID0 should be *enabled, gpe02 should be EN enabled
```

To undo it, run `sudo ./lid-fix.sh remove` and reboot.

The script rebuilds with `limine-mkinitcpio` when it's available, and otherwise falls back to `mkinitcpio -P`. With another initramfs generator (dracut, booster), load `lid-prw.aml` the way that tool supports instead.

## Rebuilding the table

`lid-prw.aml` is compiled from `lid-prw.asl`. To check it or rebuild it yourself:

```bash
iasl lid-prw.asl    # from the acpica package
```

Before trying this on another model, first check that `LID0` exists at the same path in your DSDT (`sudo acpidump -b -n DSDT && iasl -d dsdt.dat`).

## After a BIOS update

Run `./lid-fix.sh status` again. If ASUS fixes the DSDT, the override is no longer needed and can be removed.

## 2. Display brightness after hibernate

**Symptom:** after resuming from hibernation (S4), the internal display brightness drops and has to be raised manually every time.

### Cause

During cold power-on from S4, the ASUS EC resets the panel backlight (`nvidia_wmi_ec_backlight`) before the hibernation image is restored. `systemd-backlight@` only saves and loads brightness on full shutdown/boot, and `nvidia-wmi-ec-backlight` does not always reapply its cached level after the NVIDIA resume modeset.

### Fix

Two systemd oneshot units ([`display-backlight-save.service`](display-backlight-save.service) and [`display-backlight-restore.service`](display-backlight-restore.service)) paired with [`display-backlight-sleep`](display-backlight-sleep):

- Before hibernate/suspend, the current backlight value is saved to `/var/lib/display-backlight/`.
- After resume and `nvidia-resume.service`, the saved brightness is re-written to sysfs (with a 1-step nudge when sysfs still reports the cached number, forcing an actual WMI EC write) and re-applied once more 1.5 s later after modeset settles.

```bash
sudo ./backlight-fix.sh install
./backlight-fix.sh status
```

To undo it, run `sudo ./backlight-fix.sh remove`.

## Credits

Based on [rexoos/linux_sleep_fix](https://github.com/rexoos/linux_sleep_fix) for the FX507.
