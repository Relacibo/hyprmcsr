#!/bin/bash

# This script updates the PrismLauncher instance.cfg file robustly and idempotently.
# It ensures the [General] section contains the following fields, alphabetically sorted:
#   PostExitCommand= (ensure-init)
#   PreLaunchCommand= (ensure-init)
#   UseCustomCommands=true (override)
#   WrapperCommand=... (override)
# The [UI] section can be handled similarly if needed.

instance_config="$1"
wrapper_cmd="$2"

# Prepare fields for [General] (alphabetical order)
fields=(
  "OverrideCommands:override:true"
  "PostExitCommand:ensure-init:"
  "PreLaunchCommand:ensure-init:"
  "UseCustomCommands:override:true"
  "WrapperCommand:override:$wrapper_cmd"
)

# Build comma-separated strings for awk
field_names=""
field_modes=""
field_values=""
nfields=${#fields[@]}
for i in "${!fields[@]}"; do
  IFS=":" read -r f m v <<< "${fields[$i]}"
  field_names+="$f,"
  field_modes+="$m,"
  field_values+="$v,"
done
field_names="${field_names%,}"
field_modes="${field_modes%,}"
field_values="${field_values%,}"

# Update [General] section in-place
# Use mktemp for the temporary file for safety and atomicity

tmpfile=$(mktemp)
trap 'rm -f "$tmpfile"' EXIT
if awk -v nfields="$nfields" \
    -v field_names="$field_names" -v field_modes="$field_modes" -v field_values="$field_values" '
  BEGIN {
    in_section=0; i=1;
    split(field_names, fields, ",");
    split(field_modes, modes, ",");
    split(field_values, values, ",");
  }
  $0 ~ /^\[General\]/ { print; in_section=1; next }
  /^\[/ && $0 !~ /^\[General\]/ {
    if (in_section) {
      while (i <= nfields) {
        if (modes[i]=="override") print fields[i]"="values[i];
        else if (modes[i]=="ensure-init") print fields[i]"=";
        i++;
      }
    }
    in_section=0; print; next
  }
  in_section {
    # Split each line at its first equals sign instead of using the
    # gawk-specific 3-argument match() function.
    if (index($0, "=") == 0) {
      print; next
    }
    curr = $0
    sub(/=.*/, "", curr)
    if ((curr in seen_fields) && seen_fields[curr]) {
      next
    }
    while (i <= nfields && fields[i] < curr) {
      if (modes[i]=="override") print fields[i]"="values[i];
      else if (modes[i]=="ensure-init") print fields[i]"=";
      seen_fields[fields[i]] = 1
      i++;
    }
    if (i <= nfields && fields[i] == curr) {
      if (modes[i]=="override") print fields[i]"="values[i];
      else if (modes[i]=="ensure-init") print $0;
      seen_fields[curr] = 1
      i++;
      next;
    }
    print; next
  }
  { print }
  END {
    if (in_section) {
      while (i <= nfields) {
        if (modes[i]=="override") print fields[i]"="values[i];
        else if (modes[i]=="ensure-init") print fields[i]"=";
        i++;
      }
    }
  }
' "$instance_config" > "$tmpfile"
then
  :
else
  echo "Failed to update $instance_config" >&2
  exit 1
fi

if ! mv "$tmpfile" "$instance_config"; then
  echo "Failed to replace $instance_config" >&2
  exit 1
fi

# For [UI] section, add similar logic if needed.
