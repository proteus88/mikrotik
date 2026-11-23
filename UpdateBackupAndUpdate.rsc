
# Update beeyev BackupAndUpdate script
# Preserve locally configured parameters

:local scriptName "BackupAndUpdate"
:local url "https://raw.githubusercontent.com/beeyev/Mikrotik-RouterOS-automatic-backup-and-update/master/BackupAndUpdate.rsc"

:local scriptId [/system script find where name=$scriptName]

:if ([:len $scriptId] != 1) do={
    :error "BackupAndUpdate script not found or not unique"
}

:local oldSource [/system script get $scriptId source]

# Download upstream script into memory
:local response [/tool fetch url=$url \
    check-certificate=yes output=user as-value]

:local newSource ($response->"data")

:if ([:len $newSource] < 10000) do={
    :error "Downloaded script is unexpectedly small"
}

# Preserve the existing local configuration
:local settings {
    "emailAddress";
    "backupPassword";
}

:foreach setting in=$settings do={

    :local marker (":local " . $setting . " ")

    :local oldStart [:find $oldSource $marker]
    :local newStart [:find $newSource $marker]

    :if ([:typeof $oldStart] = "nil" || \
         [:typeof $newStart] = "nil") do={
        :error ("Missing setting: " . $setting)
    }

    :local oldEnd [:find $oldSource "\n" $oldStart]
    :local newEnd [:find $newSource "\n" $newStart]

    :if ([:typeof $oldEnd] = "nil" || \
         [:typeof $newEnd] = "nil") do={
        :error ("Invalid setting line: " . $setting)
    }

    :local originalLine \
        [:pick $oldSource $oldStart $oldEnd]

    :set newSource ( \
        [:pick $newSource 0 $newStart] . \
        $originalLine . \
        [:pick $newSource $newEnd [:len $newSource]] \
    )
}

# Skip if already up to date
:if ($newSource = $oldSource) do={
    :log info "BackupAndUpdate: already up to date"
    :return
}

# Check syntax before replacing the script
:do {
    :local parsedScript [:parse $newSource]
} on-error={
    :error "BackupAndUpdate: downloaded script failed syntax check"
}

# Replace source; existing scheduler remains unchanged
/system script set $scriptId source=$newSource

:log info "BackupAndUpdate: script updated; local settings preserved"
