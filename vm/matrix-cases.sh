# shellcheck shell=bash
# The cases of vm/matrix.sh. A case is a list of stages (vm/matrix-guest.sh)
# with what only the outside can do: reboots, keys, waking the machine.

# Fresh Arch: packages, setup, desktop, lock, suspend, and everything back out.
case_fresh() {
  stage install; stage setup --autologin tester; reboot || { note "FAIL - reboot after the setup"; return; }
  stage asked; ctl shot "$W/welcome.png" >/dev/null
  # Untick the first row, then up past the top: Apply is the last but one.
  ctl key ret; sleep 2; ctl shot "$W/welcome-unticked.png" >/dev/null
  ctl key up; ctl key up; ctl key ret; stage answered
  stage desktop
  stage agents; ctl shot "$W/agents.png" >/dev/null; stage agents_off
  stage settings_before
  setting "fabric-vm-two" "fabric-network hostname set fabric-vm-two" "hostnamectl hostname"
  setting "Asia/Tokyo" "fabric-region timezone set tokyo" "fabric-region timezone"
  setting "en_GB.UTF-8" "fabric-region formats set en_GB" "sed -n s/^LC_TIME=//p /etc/locale.conf"
  stage old_dns
  setting "Custom: 1.1.1.1 9.9.9.9" "fabric-network dns custom 1.1.1.1,9.9.9.9" "fabric-network dns"
  stage old_dns_gone
  setting "DHCP" "fabric-network dns dhcp" "fabric-network dns"
  stage settings_back
  stage crash
  ctl type "$PASS"; ctl key ret; sleep 2; stage unlocked a crash
  # The lock key on the locked screen types nothing into the password.
  stage hang; ctl key meta_l-shift-l; ctl type "$PASS"; ctl key ret; sleep 2; stage unlocked a hang and the lock key
  local i
  for ((i = 1; i <= ${FABRIC_MATRIX_CYCLES:-3}; i++)); do
    stage suspend; sleep 6
    ctl cmd system_wakeup; sleep 4
    stage resumed "$i"
    ctl type "$PASS"; ctl key ret; sleep 4
    stage unlocked wake "$i"
  done
  stage remove; reboot || { note "FAIL - reboot after the removal"; return; }
  stage gone
}

# WANTED "COMMAND" "QUERY": the password typed into the desktop's prompt.
setting() {
  # shellcheck disable=SC2086  # words of a command
  stage setting $2; sleep 1; ctl type "$PASS"; ctl key ret
  # shellcheck disable=SC2086
  stage setting_done "$(printf %q "$1")" $3
}

# The packages without any plugin still make a desktop.
case_noplugins() {
  stage install core; stage setup --autologin tester; reboot || { note "FAIL - reboot"; return; }
  stage desktop; stage bare
}

# Two people: choices stay personal, the login screen asks.
case_users() {
  stage install; stage second_user; stage setup; reboot || { note "FAIL - reboot"; return; }
  stage greeter; stage choices
}

# From what [fabric] serves today to this checkout, with a profile in place.
case_upgrade() {
  stage install published; stage setup --autologin tester; stage profile
  reboot || { note "FAIL - reboot"; return; }
  stage desktop; stage upgrade; stage kept; stage desktop
}

# From the oldest version still on a machine, set up by its own fabric-setup.
case_migrate() {
  stage install old; stage setup --autologin tester; stage profile; stage own_key
  reboot || { note "FAIL - reboot"; return; }
  stage old_desktop; stage upgrade; stage kept
  reboot || { note "FAIL - reboot after the upgrade"; return; }
  stage desktop; stage kept; stage migrated; stage channel
}

# Beside another desktop: it stays the default and stays as it was.
case_kde() { beside kde; }
case_gnome() { beside gnome; }
beside() {
  stage other "$1"; reboot || { note "FAIL - reboot into $1"; return; }
  stage beside "$1" before
  stage install; stage setup; stage guest_of "$1"; reboot || { note "FAIL - reboot with Fabric"; return; }
  stage beside "$1" after
  stage pick "$1"; reboot || { note "FAIL - reboot into Fabric"; return; }
  stage desktop
}

# Someone with a Hyprland of their own keeps it.
case_hyprland() { stage own_hyprland; reboot || { note "FAIL - reboot"; return; }; stage still_own; }
