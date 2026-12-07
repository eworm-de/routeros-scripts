#!rsc by RouterOS
# RouterOS script: backup-partition
# Copyright (c) 2022-2026 Christian Hesse <mail@eworm.de>
# https://rsc.eworm.de/COPYING.md
#
# provides: backup-script, order=70
# requires RouterOS, version=7.22
# requires device-mode, scheduler
#
# save configuration to fallback partition
# https://rsc.eworm.de/doc/backup-partition.md

:onerror Err {
  :global GlobalConfigReady; :global GlobalFunctionsReady;
  :retry { :if ($GlobalConfigReady != true || $GlobalFunctionsReady != true) \
      do={ :error ("Global config and/or functions not ready."); }; } delay=500ms max=50;
  :local ScriptName [ :jobname ];

  :global BackupPartitionCopyBeforeFeatureUpdate;
  :global PackagesUpdateBackupFailure;

  :global LogPrint;
  :global ScriptFromTerminal;
  :global ScriptLock;
  :global VersionToNum;

  :local CopyTo do={
    :local ScriptName [ :tostr $1 ];
    :local FallbackTo [ :toid  $2 ];
    :local PartName   [ :tostr $3 ];

    :global LogPrint;

    :onerror Err {
      /partitions/copy-to $FallbackTo;
      $LogPrint info $ScriptName ("Copied RouterOS to partition '" . $PartName . "'.");
    } do={
      $LogPrint error $ScriptName ("Failed copying RouterOS to partition '" . $PartName . "': " . $Err);
      :return false;
    }
    :return true;
  }

  :local VersionFromString do={
    :return ([ :toarray delimiter=" " $1 ]->1);
  }

  :if ([ $ScriptLock $ScriptName ] = false) do={
    :set PackagesUpdateBackupFailure true;
    :exit;
  }

  :if ([ :len [ /system/scheduler/find where name="running-from-backup-partition" ] ] > 0) do={
    $LogPrint warning $ScriptName ("Running from backup partition, refusing to act.");
    :set PackagesUpdateBackupFailure true;
    :exit;
  }

  :if ([ :len [ /partitions/find ] ] < 2) do={
    $LogPrint error $ScriptName ("Device does not have a fallback partition.");
    :set PackagesUpdateBackupFailure true;
    :exit;
  }

  :local ActiveRunning [ /partitions/find where active running ];

  :if ([ :len $ActiveRunning ] < 1) do={
    $LogPrint error $ScriptName ("Device is not running from active partition.");
    :set PackagesUpdateBackupFailure true;
    :exit;
  }

  :local ActiveRunningVal [ /partitions/get $ActiveRunning ];
  :local FallbackTo [ /partition/find where name=($ActiveRunningVal->"fallback-to") !active ];

  :if ([ :len $FallbackTo ] < 1) do={
    $LogPrint error $ScriptName ("There is no inactive partition named '" . ($ActiveRunningVal->"fallback-to") . "'.");
    :set PackagesUpdateBackupFailure true;
    :exit;
  }

  :local FallbackToVal [ /partition/get $FallbackTo ];

  :if ($ActiveRunningVal->"version" != $FallbackToVal->"version") do={
    :local Once 1;
    :while ($Once) do={
      :set Once 0;

      :if ([ :len [ /file/find where type="package" name~"^routeros-" ] ] > 0) do={
        $LogPrint warning $ScriptName ("Found package file on storage, copy is unavailable.");
        :set PackagesUpdateBackupFailure true;
        :exit;
      }

      :if ($FallbackToVal->"version" = "EMPTY") do={
        :if ([ $CopyTo $ScriptName $FallbackTo ($FallbackToVal->"name") ] = false) do={
          :set PackagesUpdateBackupFailure true;
          :exit;
        }
        :continue;
      }

      :if ([ $ScriptFromTerminal $ScriptName ] = true) do={
        :put ("The partitions have different RouterOS versions (" . \
            [ $VersionFromString ($FallbackToVal->"version") ] . " vs. " . \
            [ $VersionFromString ($ActiveRunningVal->"version") ] . "). Copy over to '" . \
            ($FallbackToVal->"name") . "'? [y/N]");
        :if (([ /terminal/inkey timeout=60 ] % 32) = 25) do={
          :if ([ $CopyTo $ScriptName $FallbackTo ($FallbackToVal->"name") ] = false) do={
            :set PackagesUpdateBackupFailure true;
            :exit;
          }
        }
        :continue;
      }

      :local Update [ /system/package/update/get ];
      :local NumInstalled [ $VersionToNum ($Update->"installed-version") ];
      :local NumLatest [ $VersionToNum ($Update->"latest-version") ];
      :local BitMask [ $VersionToNum "255.255zero0" ];
      :if ($BackupPartitionCopyBeforeFeatureUpdate = true && $NumLatest > 0 && \
           ($NumInstalled & $BitMask) != ($NumLatest & $BitMask)) do={
        :if ([ $CopyTo $ScriptName $FallbackTo ($FallbackToVal->"name") ] = false) do={
          :set PackagesUpdateBackupFailure true;
          :exit;
        }
      }
    }
  }

  :onerror Err {
    /system/scheduler/add start-time=startup name="running-from-backup-partition" \
        on-event=(":log warning (\"Running from partition '\" . " . \
        "[ /partitions/get [ find where running ] name ] . \"'!\")");
    /partitions/save-config-to $FallbackTo;
    /system/scheduler/remove "running-from-backup-partition";
    $LogPrint info $ScriptName ("Saved configuration to partition '" . ($FallbackToVal->"name") . "'.");
  } do={
    /system/scheduler/remove [ find where name="running-from-backup-partition" ];
    $LogPrint error $ScriptName ("Failed saving configuration to partition '" . \
        ($FallbackToVal->"name") . "': " . $Err);
    :set PackagesUpdateBackupFailure true;
    :exit;
  }
} do={
  :global ExitOnError; $ExitOnError [ :jobname ] $Err;
}
