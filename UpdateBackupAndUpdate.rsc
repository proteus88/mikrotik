
# ============================================================
# MikroTik RouterOS - BackupAndUpdate Automatic Script Updater
# ============================================================
#
# Updates the upstream beeyev BackupAndUpdate script while
# preserving locally configured parameters.
#
# Requirements:
#   - RouterOS v7
#   - Existing BackupAndUpdate script
#   - Valid trusted CA certificates
#   - Updater and scheduler policies must include all policies
#     assigned to the target BackupAndUpdate script.
#
# Recommended policies for the default upstream configuration:
# ftp,reboot,read,write,policy,test,password,sniff,sensitive,romon
#
# Upstream project:
# https://github.com/beeyev/Mikrotik-RouterOS-automatic-backup-and-update
# ============================================================

:local scriptName "BackupAndUpdate"
:local updaterName "UpdateBackupAndUpdate"
:local url "https://raw.githubusercontent.com/beeyev/Mikrotik-RouterOS-automatic-backup-and-update/master/BackupAndUpdate.rsc"

:local logPrefix "UpdateBackupAndUpdate: "

# Minimum expected upstream script size
:local minScriptSize 10000

# Local configuration parameters to preserve
:local settings {
    "emailAddress";
    "backupPassword";
}

:log info ($logPrefix . "Checking for updates")

# Locate the target script
:local scriptId [/system script find where name=$scriptName]

:if ([:len $scriptId] != 1) do={
    :error ($logPrefix . "Target script not found or not unique")
}

# Locate the updater script
:local updaterId [/system script find where name=$updaterName]

# Check configured script policies
:if ([:len $updaterId] = 1) do={

    :local targetPolicy [/system script get $scriptId policy]
    :local updaterPolicy [/system script get $updaterId policy]

    :foreach requiredPolicy in=$targetPolicy do={

        :local policyFound false

        :foreach availablePolicy in=$updaterPolicy do={
            :if ($requiredPolicy = $availablePolicy) do={
                :set policyFound true
            }
        }

        :if ($policyFound = false) do={
            :log error ($logPrefix . "Missing updater policy: " . $requiredPolicy)
            :error ($logPrefix . "Insufficient script permissions")
        }
    }
}

# Read the existing script source
:local oldSource [/system script get $scriptId source]

# Download upstream script into memory
:local response

:do {
    :set response [/tool fetch url=$url \
        check-certificate=yes output=user as-value]
} on-error={
    :error ($logPrefix . "Failed to download upstream script")
}

# Validate download status
:if (($response->"status") != "finished") do={
    :error ($logPrefix . "Download did not complete successfully")
}

:local newSource ($response->"data")

# Validate downloaded script size
:if ([:len $newSource] < $minScriptSize) do={
    :error ($logPrefix . "Downloaded script is unexpectedly small")
}

# Preserve existing local configuration
:foreach setting in=$settings do={

    :local marker (":local " . $setting . " ")

    :local oldStart [:find $oldSource $marker]
    :local newStart [:find $newSource $marker]

    :if ([:typeof $oldStart] = "nil" || \
         [:typeof $newStart] = "nil") do={
        :error ($logPrefix . "Missing configuration parameter: " . $setting)
    }

    :local oldEnd [:find $oldSource "\n" $oldStart]
    :local newEnd [:find $newSource "\n" $newStart]

    :if ([:typeof $oldEnd] = "nil" || \
         [:typeof $newEnd] = "nil") do={
        :error ($logPrefix . "Invalid configuration line: " . $setting)
    }

    :local originalLine \
        [:pick $oldSource $oldStart $oldEnd]

    :set newSource ( \
        [:pick $newSource 0 $newStart] . \
        $originalLine . \
        [:pick $newSource $newEnd [:len $newSource]] \
    )
}

# Skip replacement if no changes are detected
:if ($newSource = $oldSource) do={
    :log info ($logPrefix . "Already up to date")
    :return
}

# Check syntax before replacing the existing script
:do {
    :local parsedScript [:parse $newSource]
} on-error={
    :error ($logPrefix . "Downloaded script failed syntax validation")
}

# Replace the target script source
# Existing script ownership, policies and scheduler are preserved
:do {
    /system script set $scriptId source=$newSource
} on-error={
    :log error ($logPrefix . "Unable to replace target script")
    :log error ($logPrefix . "Check updater, scheduler and owner permissions")
    :error ($logPrefix . "Script update failed")
}

# Update completed successfully
:log info ($logPrefix . "Script updated successfully; local settings preserved")
