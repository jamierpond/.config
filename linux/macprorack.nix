# macprorack's wifi driver (brcmfmac) stops associating after the router moves it between bands too often; only a reboot recovers it.
{ pkgs, utils, ... }:
let
  wifiConnectionName = "ba!";
  wifiBand = "a";
  wifiBandFrequencies = {
    a = "5 GHz";
    bg = "2.4 GHz";
  };

  failedGatewayChecksBeforeReboot = 15;
  gatewayPingCount = 3;
  gatewayPingTimeoutSeconds = 2;
  firstGatewayCheckAfterBoot = "3min";
  timeBetweenGatewayChecks = "1min";

  rebootUnitName = "reboot-when-gateway-unreachable";
  failedCheckCountFile = "/run/${rebootUnitName}/failed-check-count";
  rebootedForThisOutageFile = "/var/lib/${rebootUnitName}/rebooted-for-this-outage";

  # Ubuntu's NetworkManager daemon owns the connection; its own nmcli always matches the daemon's version.
  ubuntuNetworkManagerCli = "/usr/bin/nmcli";

  rebootWhenGatewayUnreachable = pkgs.writeShellApplication {
    name = rebootUnitName;
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.iproute2
      pkgs.iputils
      pkgs.systemd
    ];
    text = ''
      readonly failedCheckCountFile="${failedCheckCountFile}"
      readonly rebootedForThisOutageFile="${rebootedForThisOutageFile}"

      isDefaultGatewayReachable() {
          local gateway
          gateway=$(ip -4 route show default | awk '/via/ { print $3; exit }')
          if [ -z "$gateway" ]; then
              return 1
          fi
          ping -q -c ${toString gatewayPingCount} -W ${toString gatewayPingTimeoutSeconds} "$gateway" >/dev/null 2>&1
      }

      readFailedCheckCount() {
          if [ -f "$failedCheckCountFile" ]; then
              cat "$failedCheckCountFile"
          else
              echo 0
          fi
      }

      rebootUnlessAlreadyRebootedForThisOutage() {
          if [ -f "$rebootedForThisOutageFile" ]; then
              echo "already rebooted once for this outage; not rebooting again until the gateway answers"
              return
          fi
          echo "rebooting: the default gateway did not answer ping for $failedCheckCount checks in a row"
          date >"$rebootedForThisOutageFile"
          systemctl reboot
      }

      if isDefaultGatewayReachable; then
          rm -f "$failedCheckCountFile" "$rebootedForThisOutageFile"
          exit 0
      fi

      failedCheckCount=$(($(readFailedCheckCount) + 1))
      echo "$failedCheckCount" >"$failedCheckCountFile"
      echo "default gateway did not answer ping, $failedCheckCount checks in a row"

      if [ "$failedCheckCount" -ge ${toString failedGatewayChecksBeforeReboot} ]; then
          rebootUnlessAlreadyRebootedForThisOutage
      fi
    '';
  };
in
{
  nixpkgs.hostPlatform = "x86_64-linux";

  # On by default, it rewrites /etc/passwd at every boot (root's shell, the nobody account, a wheel group); Ubuntu keeps managing accounts here.
  services.userborn.enable = false;

  systemd.services.lock-wifi-band = {
    description = "Keep the wifi connection ${wifiConnectionName} on band ${wifiBand} (${wifiBandFrequencies.${wifiBand}})";
    wants = [ "NetworkManager.service" ];
    after = [ "NetworkManager.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = utils.escapeSystemdExecArgs [
        ubuntuNetworkManagerCli
        "connection"
        "modify"
        wifiConnectionName
        "802-11-wireless.band"
        wifiBand
      ];
    };
  };

  systemd.services.${rebootUnitName} = {
    description = "Reboot once when the default gateway has not answered ping for ${toString failedGatewayChecksBeforeReboot} checks in a row";
    serviceConfig = {
      Type = "oneshot";
      RuntimeDirectory = rebootUnitName;
      RuntimeDirectoryPreserve = true;
      StateDirectory = rebootUnitName;
      ExecStart = "${rebootWhenGatewayUnreachable}/bin/${rebootUnitName}";
    };
  };

  systemd.timers.${rebootUnitName} = {
    description = "Check whether the default gateway answers ping ${firstGatewayCheckAfterBoot} after boot, then ${timeBetweenGatewayChecks} after each check";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = firstGatewayCheckAfterBoot;
      OnUnitActiveSec = timeBetweenGatewayChecks;
    };
  };
}
