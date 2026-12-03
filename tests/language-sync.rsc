#!rsc by RouterOS
# Only source fragments with simulated device operations run here.
:global SyncPartition;
:global SyncCleanup;
:global SyncDoh;
:global ScriptLanguage;
:global LanguageActive;
:global LogPrint;
:global SyncLeases {
  "eligible"={ "mac-address"="02:00:00:00:00:01"; "server"="wpa-dhcp" };
  "other-server"={ "mac-address"="02:00:00:00:00:02"; "server"="ordinary-dhcp" };
};
:global SyncMadeStatic;
:global SyncMessages;
:local SavedLogPrint $LogPrint;
:set LogPrint do={ :global SyncMessages; :set SyncMessages ($SyncMessages, $3); };
:foreach Locale in={ "en"; "pt-BR" } do={
  :set ScriptLanguage $Locale;
  :set LanguageActive "pt-BR";
  :local Expected "The partitions have different RouterOS versions (7.23.2 vs. 7.24.5). Copy over to 'backup'? [y/N]";
  :local Connected "Client with mac address 02:00:00:00:00:01 connected to WPA (wpa-dhcp), making lease static.";
  :if ($Locale = "pt-BR") do={
    :set Expected "As parti\C3\A7\C3\B5es possuem vers\C3\B5es diferentes do RouterOS (7.23.2 vs. 7.24.5). Copiar para 'backup'? [y/N]";
    :set Connected "O cliente com endere\C3\A7o MAC 02:00:00:00:00:01 conectou-se ao WPA (wpa-dhcp); tornando a concess\C3\A3o est\C3\A1tica.";
  }
  :if ([ $SyncPartition ] != $Expected) do={ :error "Partition version hint failed"; }
  :set SyncMadeStatic ({});
  :set SyncMessages ({});
  $SyncCleanup;
  :if ([ :len $SyncMadeStatic ] != 1 || ($SyncMadeStatic->0) != "eligible" || \
       [ :len $SyncMessages ] != 1 || ($SyncMessages->0) != $Connected) do={
    :error "Hotspot lease eligibility/server diagnostic failed";
  }
}
:global SyncFetchMode;
:global SyncFetchCalls;
:global SyncFetch do={
  :global SyncFetchMode;
  :global SyncFetchCalls;
  :set SyncFetchCalls ($SyncFetchCalls, $1);
  :if ($SyncFetchMode = "unsupported" && $1 = "http2") do={ :error "bad parameter http-version"; }
  :if ($SyncFetchMode = "fatal") do={ :error "fixture TLS failure"; }
  :return ({ "data"="doh-check-OK" });
};
:foreach Mode in={ "success"; "unsupported"; "fatal" } do={
  :set SyncFetchMode $Mode;
  :set SyncFetchCalls ({});
  :local Error "";
  :local Data;
  :onerror Err { :set Data [ $SyncDoh ]; } do={ :set Error $Err; }
  :if (($SyncFetchCalls->0) != "http2") do={ :error "DoH did not prefer HTTP/2"; }
  :if ($Mode = "fatal") do={
    :if (!($Error ~ "^fixture TLS failure") || [ :len $SyncFetchCalls ] != 1) do={ :error "DoH fatal error was masked"; }
  } else={
    :if ($Error != "" || $Data != "doh-check-OK") do={ :error "DoH request/fallback failed"; }
    :if ($Mode = "unsupported" && ([ :len $SyncFetchCalls ] != 2 || ($SyncFetchCalls->1) != "default")) do={ :error "DoH unsupported-parameter fallback failed"; }
    :if ($Mode = "success" && [ :len $SyncFetchCalls ] != 1) do={ :error "DoH unexpected fallback"; }
  }
}
:put "Partition version prompts, Hotspot lease cleanup and DoH HTTP/2 fallback tests passed.";
:set LogPrint $SavedLogPrint;
