# Wireless Android Auto and CarPlay in the shared settings page (mib-settings).
# The values are in memory only, written by page.sh; every change goes through page_set.sh.
app mib2h-wireless
    title    "Wireless"
    version  "test"
    store    kv "/tmp/wlaa.page"

group "Android Auto and CarPlay"

action start
    label    "Start now"
    run      "/mnt/app/eso/aabt/wlaa_start.sh"

action stop
    label    "Stop"
    run      "/mnt/app/eso/aabt/wlaa_stop.sh"

switch ANDROID_AUTO
    label    "Wireless Android Auto"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"

switch CARPLAY
    label    "Wireless CarPlay (no picture yet)"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"

switch START_BY_ITSELF
    label    "Start by itself"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"

group "Hotspot and Wi-Fi"

switch HOTSPOT
    label    "Hotspot"
    on       1
    off      0
    apply    live
    writer   "/mnt/app/eso/aabt/page_set.sh"

info HOTSPOT_NAME
    label    "Name"

info HOTSPOT_PASSWORD
    label    "Password"

action hotspot_new
    label    "New name and password"
    run      "/mnt/app/eso/aabt/hotspot_new.sh"
    confirm  "Other devices on this hotspot must join again."

action hotspot_old
    label    "Old name and password back"
    run      "/mnt/app/eso/aabt/hotspot_old.sh"

choice CAR_WIFI
    label    "Car's own Wi-Fi"
    values   normal paused off
    names    "Normal" "Paused while a phone is on" "Always off"
    apply    live
    writer   "/mnt/app/eso/aabt/page_set.sh"
