#!/usr/bin/env bash
##################################################
## civi-zero                                    ##
##                                              ##
## Reinstall CiviCRM                            ##
## Quickly reinitialize Civi DB, keep files     ##
##                                              ##
## Options:                                     ##
##   $1 Install dir, where to install CiviCRM   ##
##   $* Flags (optional)                        ##
##        --sample: load sample data to CiviCRM ##
##################################################

# Strict mode
set -eufo pipefail
shopt -s inherit_errexit
IFS=$'\n\t'

# Include library
base_dir=$(builtin cd "$(dirname "${0}")/.." >/dev/null 2>&1 && pwd)
# shellcheck source=bin/library.sh
. "${base_dir}/bin/library.sh"

# Include configs
# shellcheck source=cfg/install.cfg
. "${base_dir}/cfg/install.cfg"
# shellcheck disable=SC1091
[[ -r "${base_dir}/cfg/install.local.cfg" ]] && . "${base_dir}/cfg/install.local.cfg"

# Parse options
install_dir="${1:-${base_dir}}"
install_dir=$(realpath "${install_dir}")
[[ "$#" -gt 0 ]] && shift
config_template="${install_dir}/web/modules/contrib/civicrm/civicrm.config.php.drupal"

# Parse flags
load_sample=
for flag in "${@}"; do
    case "${flag}" in
        --sample) load_sample=1 ;;
        *) ;;
    esac
done

if [[ -z "${load_sample}" ]]; then
    print-header Init DB...
    GENCODE_CONFIG_TEMPLATE="${config_template}" "${install_dir}/vendor/civicrm/civicrm-core/bin/setup.sh" -sd
    print-finish
else
    print-header "Init DB & load sample data..."
    GENCODE_CONFIG_TEMPLATE="${config_template}" "${install_dir}/vendor/civicrm/civicrm-core/bin/setup.sh" -se
    print-finish
fi

# Re-enable core extensions and synchronize CMS users, sample data installation erases all civi tables
print-header Re-enable core extensions...
sudo -u www-data cv ext:enable --no-interaction --cwd="${install_dir}" "${civi_extensions[@]}"
print-finish
print-header Synchronize CMS users...
sudo -u www-data cv cli --no-interaction --cwd="${install_dir}" <<<"CRM_Utils_System::synchronizeUsersIfAllowed()"
print-finish

"${base_dir}/bin/clear-cache.sh" "${install_dir}"

print-status Login to site...
cookies=$(mktemp)
OTP=$("${install_dir}/vendor/bin/drush" user:login --uri="${civi_domain}" --no-browser --yes)
response=$(curl-get "${OTP}" /dev/stdout --cookie-jar "${cookies}")
if ! grep -qs '^<!DOCTYPE html>' <<<"${response}"; then
    print-error Not HTML response from login page
    echo "${response}"
    exit 1
fi
print-finish

print-finish CiviCRM reinstalled!

exit 0
